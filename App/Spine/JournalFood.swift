import Actions
import Engine
import Foundation
import Store
import SwiftUI

/// A shelf document read as its model, with the document beside it for the write that follows.
struct Shelved<T> {
    let doc: ShelfDoc
    let value: T
    var id: String { doc.id }
}

/// The food shelves as screens read them: one place, whether the person is alone or in a household. Every page of
/// the meal plan and the household reads these and writes through the actions, which reach the same shelves by
/// `Journal.foodShelves()`.
extension JournalModel {
    var shelfHome: ShelfHome { foodShelves?.home ?? .own(uid: uid) }

    private func shelved<T>(_ shelf: FoodShelf, _ read: (JSONObject) -> T?) -> [Shelved<T>] {
        (foodShelves?[shelf] ?? []).compactMap { doc in read(doc.body).map { Shelved(doc: doc, value: $0) } }
    }

    /// By place (fridge, freezer, cupboard), then name, as the frozen app lists them.
    var kitchen: [KitchenEntry] { derived.kitchen.value }

    func makeKitchen() -> [KitchenEntry] {
        let order: [KitchenPlace] = [.fridge, .freezer, .cupboard]
        return shelved(.kitchenItems, KitchenItem.read)
            .map { KitchenEntry(id: $0.id, item: $0.value, createdAtMs: $0.doc.createdAtMs ?? $0.value.atMs) }
            .sorted {
                let a = order.firstIndex(of: $0.item.place) ?? 0, b = order.firstIndex(of: $1.item.place) ?? 0
                return (a, sameName($0.item.name), $0.id) < (b, sameName($1.item.name), $1.id)
            }
    }

    /// One plan a week, the later set winning, newest week first. From this week on, a child with a lowering held on
    /// this phone is off the meals the lower step no longer allows, and a plan left with none is not shown.
    var mealPlans: [Shelved<MealPlan>] { derived.mealPlans.value }

    func makeMealPlans() -> [Shelved<MealPlan>] {
        var byWeek: [String: Shelved<MealPlan>] = [:]
        for plan in shelved(.mealPlans, { MealPlan.read(.object($0)) }) {
            if let had = byWeek[plan.value.weekStart], had.value.atMs >= plan.value.atMs { continue }
            byWeek[plan.value.weekStart] = plan
        }
        let plans = byWeek.values.sorted { $0.value.weekStart > $1.value.weekStart }
        let held = heldLowerings.owed(in: shelfHome)
        guard !held.isEmpty else { return plans }
        let saved = savedChildren
        let monday = today.adding(days: -today.weekdayIndex).text
        return plans.compactMap { plan in
            guard plan.value.weekStart >= monday else { return plan }
            var body = plan.doc.body
            for h in held {
                guard let before = saved.first(where: { $0.id == h.childId })?.value,
                    let now = MealPlan.read(.object(body))
                else { continue }
                let after = heldLowerings.applied(to: before, id: h.childId, in: shelfHome)
                let off = MilkLadder.afterLowering(
                    now, extras: mealExtras(planID: plan.id), childID: h.childId, before: before, after: after,
                    table: LadderCharts.table, gate: ladderGate)
                guard !off.isEmpty else { continue }
                guard let next = ChildOffMeals.rewrite(body, childID: h.childId, meals: Set(off.map(\.id))) else { return nil }
                body = next
            }
            return MealPlan.read(.object(body)).map { Shelved(doc: plan.doc, value: $0) }
        }
    }

    /// The plan of the week `day` is in.
    func mealPlan(weekOf day: DayKey) -> Shelved<MealPlan>? {
        let monday = day.adding(days: -day.weekdayIndex).text
        return mealPlans.first { $0.value.weekStart == monday }
    }

    func mealPlan(id: String) -> Shelved<MealPlan>? { mealPlans.first { $0.id == id } }

    func ticks(of plan: Shelved<MealPlan>) -> ShoppingTicks? {
        plan.doc.ticks.flatMap { ShoppingTicks.read(.object($0)) }.flatMap { $0.planAtMs == plan.value.atMs ? $0 : nil }
    }

    func mealExtras(planID: String) -> MealExtras? {
        foodShelves?[.mealExtras].first { $0.id == planID }.flatMap { MealExtras.read(.object($0.body)) }
    }

    /// Oldest first, which is the order the coach's `c1` to `c4` handles follow. A step lowered on this phone with
    /// no connection is in force here until the household holds it.
    var children: [Shelved<Dependent>] { derived.children.value }

    func makeChildren() -> [Shelved<Dependent>] {
        let home = shelfHome
        return savedChildren.map { Shelved(doc: $0.doc, value: heldLowerings.applied(to: $0.value, id: $0.id, in: home)) }
    }

    /// As the shelf holds them.
    private var savedChildren: [Shelved<Dependent>] {
        shelved(.dependents, { Dependent.read(.object($0)) })
            .sorted { ($0.doc.createdAtMs ?? 0, $0.id) < ($1.doc.createdAtMs ?? 0, $1.id) }
    }

    enum Lowered { case saved, held, notSaved }

    /// Lowers a child's step. In a household with no connection the lowering is held on this phone, in force here at
    /// once, and saved when the household is next heard from.
    func lowerLadder(_ childID: String, to step: Int64) async -> Lowered {
        let input = ChildSetLadder.Input(childId: childID, step: step, lowerOnly: true)
        guard let receipt = try? await runner.run(ChildSetLadder.self, input, ctx: context(via: .sheet), confirmed: true) else {
            return .notSaved
        }
        switch receipt.outcome {
        case .applied:
            show(UndoOffer(id: receipt.id, words: receipt.words, token: nil, refused: false))
            return .saved
        case .refused([.notReached]):
            guard case .household(let hid, _) = shelfHome else { return .notSaved }
            keepHeld(heldLowerings.holding(HeldLowering(hid: hid, childId: childID, step: step)))
            return .held
        default:
            return .notSaved
        }
    }

    private func keepHeld(_ next: HeldLowerings) {
        guard next != heldLowerings else { return }
        heldLowerings = next
        deviceFile(.heldLadder)?.write(next)
    }

    /// Once the household is heard from: drops the lowerings it already holds, then saves the rest, the child taken
    /// off the planned meals first and the step last, so a step saved means the plans were reached too.
    func flushHeldLowerings() {
        guard let shelves = foodShelves, shelves.fromServer, !flushingHeld else { return }
        let home = shelves.home
        keepHeld(heldLowerings.settled(by: savedChildren.map { ($0.id, $0.value) }, in: home))
        let owed = heldLowerings.owed(in: home)
        guard !owed.isEmpty else { return }
        flushingHeld = true
        Task {
            defer { flushingHeld = false }
            let ctx = context(via: .sheet)
            for h in owed {
                let plans = mealPlans
                var reached = true
                for plan in plans {
                    guard let stored = foodShelves?[.mealPlans].first(where: { $0.id == plan.id }),
                        let was = MealPlan.read(.object(stored.body))
                    else { continue }
                    let left = Set(PlannedMealRef.all(in: plan.value).filter { $0.meal.children.contains { $0.id == h.childId } }.map(\.ref.id))
                    let off = PlannedMealRef.all(in: was).filter { ref, meal in
                        meal.children.contains { $0.id == h.childId } && !left.contains(ref.id)
                    }.map(\.ref.id)
                    guard !off.isEmpty else { continue }
                    let r = try? await runner.run(ChildOffMeals.self, .init(childId: h.childId, planId: plan.id, meals: off), ctx: ctx)
                    if r?.outcome != .applied { reached = false }
                }
                guard reached else { return }
                let input = ChildSetLadder.Input(childId: h.childId, step: h.step, lowerOnly: true)
                guard (try? await runner.run(ChildSetLadder.self, input, ctx: ctx, confirmed: true))?.outcome == .applied else { return }
                keepHeld(HeldLowerings(heldLowerings.held.filter { $0 != h }))
            }
        }
    }

    /// Newest first. Always the person's own: a household has no spend shelf.
    var shops: [LoggedFoodSpend] {
        shelved(.foodSpend, { FoodSpend.read(.object($0)) }).map { LoggedFoodSpend(id: $0.id, entry: $0.value) }
            .sorted { $0.entry.atMs > $1.entry.atMs }
    }

    var shoppingExtras: ShoppingExtras? { foodShelves?[.shopping].first.flatMap { ShoppingExtras.read(.object($0.body)) } }

    /// The household's dinner time, or a person alone's from their app state; minutes after midnight, nil where none
    /// is set.
    var dinnerMinute: Int? {
        guard shelfHome.shared else { return appState.dinnerMinute }
        return foodShelves?[.dinner].first.flatMap { DinnerSettings.read(.object($0.body)) }?.minute
    }

    var tonight: Tonight? { derived.tonight.value }

    var shoppingList: ShoppingList { derived.shoppingList.value }

    func makeShoppingList() -> ShoppingList { shoppingList(weekOf: today) }

    /// The list for the plan of the week `day` is in, with the lines added by hand.
    func shoppingList(weekOf day: DayKey) -> ShoppingList {
        let plan = mealPlan(weekOf: day)
        return ShoppingList.of(
            plan: plan?.value, ticks: plan.flatMap(ticks), kitchen: kitchen, extras: shoppingExtras, today: today)
    }

    /// The other member of an open household.
    var partnerID: String? {
        if case .household(_, let members) = shelfHome { members.first { $0 != uid } } else { nil }
    }

    /// What a member is called on a page: "You", the name their summary shares, else "Partner".
    func memberName(_ id: String) -> String {
        if id == uid { return "You" }
        if let child = children.first(where: { $0.id == id }) { return child.value.name }
        return household?.summaries[id]?.name ?? "Partner"
    }

    /// Whether a ladder step may act. Shut until the shelves have been heard from the server, so a phone that has
    /// not yet learned it is in a household never opens it; then open for a person alone, and in a household only
    /// once no member's phone runs the frozen app.
    var ladderGate: LadderGate {
        guard let shelves = foodShelves, shelves.fromServer else { return .closed }
        switch shelves.home {
        case .own: return .open
        case .household(_, let members):
            guard let household, household.fromServer else { return .closed }
            return SchemaGate.passed(members: members, summaries: household.summaries) ? .open : .closed
        }
    }
}

/// The ladder table this build holds: `ladder-charts.json` in the bundle, the same bytes as `functions/` holds.
enum LadderCharts {
    static let table: LadderTable = {
        guard let url = Bundle.main.url(forResource: "ladder-charts", withExtension: "json"), let data = try? Data(contentsOf: url),
            let value = try? JSON.decode(data)
        else { return .empty }
        return LadderTable.read(value) ?? .empty
    }()
}

/// What the Needs engine reads about food: tonight's dinner, the weigh-in day and children whose ladder step waits
/// for a confirm.
@MainActor enum FoodNeeds {
    /// The food Need kinds whose pages are built. Each owner lists its own in its own file; a kind is raised and
    /// joins the walk-through only once it is there.
    static var builtKinds: Set<NeedKind> { MealWeekNeeds.built.union(BodyNeeds.built).union(ChildrenNeeds.built) }

    static func fill(_ input: inout NeedsInput, _ journal: JournalModel) {
        let built = builtKinds
        if built.contains(.ladderConfirm) {
            let table = LadderCharts.table
            input.ladderUnconfirmed = journal.children
                .filter { MilkLadder.awaitsConfirm($0.value, table: table) }
                .map(\.id)
        }
        if built.contains(.tonight), let tonight = journal.tonight {
            input.dinnerToday = DinnerFact(id: tonight.ref.id, name: tonight.meal.name, eaten: tonight.eaten)
        }
        if built.contains(.weighIn), let weekday = journal.weighInWeekday {
            let today = journal.today.text
            let all = journal.weighIns.map(\.weighIn)
            let model = journal.days
            input.weighIn = WeighInFacts(
                weekdayIndex: weekday, lastWeight: all.max { $0.atMs < $1.atMs }?.kg,
                weighedToday: all.contains { model.day(containing: Date(timeIntervalSince1970: Double($0.atMs) / 1000)).text == today },
                minute: journal.weighInMinute)
        }
    }
}

extension View {
    /// Keeps the journal's weigh-in day in step with Settings, where it is 0 for none and 1 for Monday through 7.
    @MainActor func keepsFoodNeeds() -> some View { modifier(FoodNeedsKeeper()) }
}

private struct FoodNeedsKeeper: ViewModifier {
    @Environment(JournalModel.self) private var journal
    @Environment(SettingsModel.self) private var settings

    func body(content: Content) -> some View {
        let day = WeighInReminder.day(journal, settings)
        let minute = settings.number(.weighInTime)
        content.task(id: [day, minute]) {
            journal.weighInMinute = minute
            journal.weighInWeekday = (1...7).contains(day) ? day - 1 : nil
        }
    }
}
