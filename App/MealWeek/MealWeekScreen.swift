import Actions
import CoachPhone
import Engine
import Kit
import Store
import SwiftUI

/// Food › Week: this week's dinners, a day a row, and next week's once this one is nearly done, with Shopping under
/// them.
struct MealWeekScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(ConversationModel.self) private var conversation

    var body: some View {
        Page("Food", back: { navigator.back() }) {
            let weeks = weeks
            let open = MealPlanning.open(weeks, journal: journal)
            let unplanned = weeks.allSatisfy { journal.mealPlan(weekOf: $0) == nil }
            let planWithCoach = {
                guard let first = open.first else { return }
                MealPlanning.days = open
                navigator.openCoach()
                Task { await conversation.planDay(MealPlanning.ask(first, slots: [], another: false, journal: journal)) }
            }
            Text("Dinners").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader).padding(.top, Space.l)
            if unplanned, !open.isEmpty { PrimaryButton("Plan with the coach", action: planWithCoach).padding(.top, Space.xl) }
            ForEach(weeks, id: \.self) { monday in
                if weeks.count > 1 {
                    Text(monday == weeks[0] ? "This week" : "Next week").type(TrainType.eyebrow, .muted).textCase(.uppercase)
                        .accessibilityAddTraits(.isHeader).padding(.top, Space.xl)
                }
                days(monday).padding(.top, weeks.count > 1 ? Space.xs : Space.xl)
            }
            VStack(alignment: .leading, spacing: 0) {
                if !unplanned, !open.isEmpty { LinkRow("Plan with the coach", action: planWithCoach) }
                LinkRow("Shopping") { navigator.open(.shopping) }
                if journal.mealPlan(weekOf: weeks[0]) != nil {
                    LinkRow("Who cooks and when") { navigator.start(.dinners(week: weeks[0])) }
                }
            }
            .padding(.top, Space.xxl)
        }
    }

    /// Next week joins on Friday, when people shop for it, or as soon as it holds a plan.
    private var weeks: [DayKey] {
        let monday = journal.today.monday
        let next = monday.adding(days: 7)
        return journal.today.weekdayIndex >= 4 || journal.mealPlan(weekOf: next) != nil ? [monday, next] : [monday]
    }

    private func days(_ monday: DayKey) -> some View {
        let today = journal.today
        let plan = journal.mealPlan(weekOf: monday)
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(0..<7, id: \.self) { offset in
                let day = monday.adding(days: offset)
                let dinner = plan.flatMap { MealWeekWords.dinner(on: day, in: $0.value) }
                let typed = dinner == nil && day >= today ? journal.typedDinners.on(day, slot: MealSlot.dinner.rawValue) : nil
                let open = dinner != nil || day >= today
                let name = dinner?.name ?? typed?.name
                LinkRow(
                    name ?? "", lead: MealWeekWords.weekdays[offset],
                    value: typed.map { MealWeekWords.value($0, offline: journal.typedDinners.offline) }
                        ?? MealWeekWords.value(dinner, day: day, today: today),
                    ink: dinner == nil ? .muted : .text, chevron: open
                ) {
                    if let plan, let dinner {
                        let ref = PlannedMealRef(week: plan.value.weekStart, day: day.text, slot: .dinner, name: dinner.name)
                        navigator.open(.recipe(planID: plan.id, mealID: ref.id))
                    } else if open {
                        navigator.start(.planSlot(day: day, slot: MealSlot.dinner.rawValue))
                    }
                }
                .accessibilityLabel("\(journal.longDayWords(day)), no dinner\(open ? ", add one" : "")", isEnabled: name == nil)
            }
        }
    }
}

enum MealWeekNeeds {
    static let built: Set<NeedKind> = [.tonight]
}

enum MealWeekWords {
    static let weekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    /// A day's first dinner that is not a child's alone.
    static func dinner(on day: DayKey, in plan: MealPlan) -> PlannedMeal? {
        plan.days.first { $0.day == day.text }?.meals.first { $0.slot == .dinner && !$0.childOnly }
    }

    static func value(_ dinner: PlannedMeal?, day: DayKey, today: DayKey) -> String? {
        guard let dinner else { return nil }
        if dinner.made != nil { return "Had" }
        if dinner.leftover != nil { return "Leftovers" }
        return day == today ? "Tonight" : nil
    }

    /// A typed name not on the plan yet.
    static func value(_ typed: TypedDinner, offline: Bool) -> String {
        if typed.refused != nil { return "Not added" }
        return offline ? "Offline" : "Writing the recipe"
    }

    static let kitchenLeft = "Logged. The kitchen wasn't updated."
}

// MARK: What the plan actions read from the engine

/// The plan checks' refusal, kept from inside an action's check so the page can say it in the check's own words.
final class PlanRefusalBox: @unchecked Sendable {
    private let lock = NSLock()
    private var held: MealPlanRefusal?
    var value: MealPlanRefusal? { lock.withLock { held } }
    func set(_ r: MealPlanRefusal?) { lock.withLock { held = r } }
}

extension JournalModel {
    /// The engine's halves of the plan actions: the plan checks and the kitchen's takes. Every surface that runs
    /// `mealPlan.editMeal` or `mealPlan.had`, the coach's included, needs these on its context.
    func foodContext(_ ctx: inout ActionContext) {
        let input = planCheckInput()
        let extras = Dictionary(mealPlans.map { ($0.id, mealExtras(planID: $0.id)) }, uniquingKeysWith: { a, _ in a })
        ctx.mealPlanCheck = { plan, planID, byHand, after in
            var i = input
            i.byHand = byHand
            i.extras = after ?? planID.flatMap { extras[$0] ?? nil }
            return PlanCheck.refusal(plan, i)?.code
        }
        ctx.recipeTakes = { meal, kitchen, maxItems in
            KitchenTake.recipeTakes(
                meal, kitchen: kitchen.map { KitchenEntry(id: $0.id, item: $0.item, createdAtMs: $0.createdAtMs) }, maxItems: maxItems
            ).uses.map { ($0.id, $0.amount) }
        }
    }

    /// What the plan checks know of this person, their household and children.
    func planCheckInput() -> PlanCheckInput {
        var input = PlanCheckInput(now: clock(), zone: timeZone, person: uid)
        if shelfHome.shared { input.household = shelfHome }
        input.children = children.map { ($0.id, $0.value) }
        let dairyFree = appState.intake.answers.first { $0.id == "body.dairyFree" }?.answer
        if dairyFree?.yes == true || dairyFree?.choices?.contains("Yes") == true { input.milkFree.insert(uid) }
        if let partnerID, household?.summaries[partnerID]?.diet?.dairyFree == true { input.milkFree.insert(partnerID) }
        input.ladderTable = LadderCharts.table
        input.ladder = ladderGate
        return input
    }

    /// A plan action from the person's tap, with the engine's halves on its context; an applied change goes in the
    /// Undo bar. A refusal is the page's to say.
    @discardableResult
    func runPlan<A: Action>(_ action: A.Type, _ input: A.Input, adjust: (inout ActionContext) -> Void = { _ in }) async
        -> ActionReceipt?
    {
        var ctx = context(via: .sheet)
        adjust(&ctx)
        guard let receipt = try? await runner.run(action, input, ctx: ctx, confirmed: true) else { return nil }
        if receipt.outcome == .applied {
            refreshWhole(receipt.refs)
            if let token = receipt.undo {
                offer(SettingChange(changes: [:], previous: [:]), words: receipt.words) {
                    Task { _ = await self.undo(token, via: .sheet) }
                }
            }
        }
        return receipt
    }
}

// MARK: A slot chosen by hand

/// What to have in one slot, by hand: the dishes the plans have held, newest recipe of each. A dish a child on the
/// slot may not have is left out.
struct PlanSlotFlow: View {
    let day: DayKey
    let slot: String
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(CoachCenter.self) private var coach: CoachCenter?
    @State private var refused: String?
    @State private var saving = false
    @State private var typed = ""

    var body: some View {
        let replacing = replaced
        let all = DishesHad.of(journal.mealPlans.map(\.value), today: journal.today)
            .filter { sameName($0.meal.name) != replacing.map { sameName($0.meal.name) } }
        let plans = journal.mealPlans.map { (id: $0.id, plan: $0.value, extras: journal.mealExtras(planID: $0.id)) }
        let dishes = all.map { offer($0, replacing: replacing, plans: plans) }.filter { allowed($0, replacing: replacing) }
        let name = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        FlowPage(
            replacing.map { "Instead of \($0.meal.name)" } ?? "What's for dinner?", eyebrow: journal.longDayWords(day),
            leave: FlowAction("Close") { navigator.endFlow() },
            primary: name.isEmpty ? nil : FlowAction("Add \(name)", enabled: !saving) { add(name, replacing: replacing) }
        ) {
            VStack(alignment: .leading, spacing: ChoiceRow.gap) {
                if dishes.isEmpty {
                    Text(all.isEmpty ? "No dishes yet" : "Nothing \(eaters(replacing)) can have yet").type(TypeScale.body, .muted)
                } else {
                    Text("Dishes you've had").type(TrainType.eyebrow, .muted).textCase(.uppercase).padding(.bottom, Space.xs)
                    ForEach(dishes) { dish in
                        ChoiceRow(dish.meal.name) { pick(dish, replacing: replacing) }.disabled(saving)
                    }
                }
                Text("Type a name").type(TrainType.eyebrow, .muted).textCase(.uppercase).padding(.top, Space.l).padding(.bottom, Space.xs)
                KitField("Chilli", text: $typed).startsTyping(dishes.isEmpty)
                    .submitLabel(.done)
                    .onSubmit { if !name.isEmpty { add(name, replacing: replacing) } }
                    .onChange(of: typed) { _, now in if now.count > Self.longestName { typed = String(now.prefix(Self.longestName)) } }
                    .disabled(saving)
                if let refused { Text(refused).type(TypeScale.body, .danger).padding(.top, Space.s) }
            }
        }
        .onAppear(perform: showRefusal)
    }

    /// `mealPlan.editMeal`'s longest dish name.
    static let longestName = 60

    /// A typed name the checks refused: said here once, then forgotten.
    private func showRefusal() {
        guard let held = journal.typedDinners.on(day, slot: slot), let words = held.refused else { return }
        refused = "\(held.name): \(words)"
        journal.typedDinners.remove(held.id)
    }

    /// The coach writes the recipe; offline, the name waits for the next connection (`TypedDinnerFiller`).
    private func add(_ name: String, replacing: Slot?) {
        saving = true
        refused = nil
        Task {
            defer { saving = false }
            guard let coach else { return refused = LongGate.words(.consent) }
            let gate = await coach.gate(needs: [.food])
            if gate != .offline, let words = LongGate.words(gate) { return refused = words }
            journal.typedDinners.add(name, day: day, slot: slot, replaces: replacing != nil, at: journal.clock())
            navigator.endFlow()
        }
    }

    typealias Slot = (planID: String, id: String, meal: PlannedMeal)

    /// The slot's current meal, which a pick replaces.
    private var replaced: Slot? {
        guard let plan = journal.mealPlan(weekOf: day), let mealSlot = MealSlot(rawValue: slot),
            let meal = plan.value.days.first(where: { $0.day == day.text })?.meals
                .first(where: { $0.slot == mealSlot && $0.leftover == nil && !$0.childOnly })
        else { return nil }
        return (plan.id, PlannedMealRef(week: plan.value.weekStart, day: day.text, slot: mealSlot, name: meal.name).id, meal)
    }

    private func children(_ slot: Slot?) -> [Shelved<Dependent>] {
        guard let kids = slot?.meal.children, !kids.isEmpty else { return [] }
        return journal.children.filter { c in kids.contains { $0.id == c.id } }
    }

    private func eaters(_ slot: Slot?) -> String {
        let names = children(slot).map(\.value.name)
        return names.count == 1 ? names[0] : "the children"
    }

    /// A dish as offered: its latest recipe, with the confirmed milk form of that recipe from the plan it first came
    /// from. Where only an earlier recipe has one, that recipe, when a child allergic to milk eats the slot.
    private func offer(_ dish: DishHad, replacing: Slot?, plans: [(id: String, plan: MealPlan, extras: MealExtras?)]) -> Offer {
        guard let source = CarriedForm.source(named: dish.meal.name, recipe: dish.meal, plans: plans) else {
            return Offer(meal: dish.meal, source: nil)
        }
        if CarriedForm.sameRecipe(source.meal, dish.meal) { return Offer(meal: dish.meal, source: source) }
        let milk = children(replacing).contains { ChildFood.allergicToMilk($0.value) }
        return milk ? Offer(meal: source.meal, source: source) : Offer(meal: dish.meal, source: nil)
    }

    struct Offer: Identifiable {
        let meal: PlannedMeal
        let source: FormSource?
        var id: String { sameName(meal.name) }
    }

    /// The child rules over the dish as it would sit in the slot, so no dish is offered that the checks refuse. A
    /// dish with no confirmed milk form is offered to no child allergic to milk.
    private func allowed(_ offer: Offer, replacing: Slot?) -> Bool {
        let names = [offer.meal.name] + offer.meal.ingredients.map(\.name)
        let food = LadderFood(milkForm: offer.source?.form)
        return children(replacing).allSatisfy { c in
            names.allSatisfy { ChildFood.refusal($0, child: c.value, today: journal.today) == nil }
                && MilkLadder.ladderAllows(c.value, food, table: LadderCharts.table, gate: journal.ladderGate)
        }
    }

    private func pick(_ offer: Offer, replacing: Slot?) {
        let input = MealPlanEditMeal.Input(
            day: day.text, slot: slot, mealID: replacing?.id, dish: .init(offer.meal),
            formFrom: offer.source.map { .init(planId: $0.planID, mealId: $0.mealID) })
        let box = PlanRefusalBox()
        let check = journal.planCheckInput()
        saving = true
        refused = nil
        Task {
            defer { saving = false }
            let receipt = await journal.runPlan(MealPlanEditMeal.self, input) { ctx in
                ctx.mealPlanCheck = { plan, _, byHand, extras in
                    var i = check
                    i.byHand = byHand
                    i.extras = extras
                    let r = PlanCheck.refusal(plan, i)
                    box.set(r)
                    return r?.code
                }
            }
            switch receipt?.outcome {
            case .applied:
                if let held = journal.typedDinners.on(day, slot: slot) { journal.typedDinners.remove(held.id) }
                navigator.endFlow()
            case .refused:
                refused =
                    box.value.flatMap { PlanCheck.words($0, childName: { id in journal.children.first { $0.id == id }?.value.name }) }
                    ?? receipt?.words
            default: refused = "That wasn't saved. Try it again."
            }
        }
    }
}

// MARK: Tonight

/// The Tonight Need's page: the dish, "I had this", "Change", who cooks, and what to use first.
struct TonightPage: View {
    let done: () -> Void
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.walkThroughStep) private var step
    @State private var line: String?
    @State private var busy = false

    init(done: @escaping () -> Void, line: String? = nil) {
        self.done = done
        _line = State(initialValue: line)
    }

    var body: some View {
        let tonight = journal.tonight
        FlowPage(
            tonight?.meal.name ?? "Nothing planned", eyebrow: "Tonight", page: step?.page ?? 0, of: step?.pages ?? 1,
            back: step?.back, leave: WalkThroughStep.leave(step, done: done),
            primary: line == nil ? nil : FlowAction("Done", ink: .text) { done() }, secondary: step?.more
        ) {
            VStack(alignment: .leading, spacing: ChoiceRow.gap) {
                if let line {
                    Text(line).type(TypeScale.body, .muted)
                } else if let tonight {
                    if !tonight.eaten { ChoiceRow("I had this") { had(tonight) }.disabled(busy) }
                    ChoiceRow("Change", quiet: true) { navigator.start(.planSlot(day: journal.today, slot: MealSlot.dinner.rawValue)) }
                    ChoiceRow("Had something else", quiet: true) { navigator.start(.meal(day: journal.today)) }
                    TonightRows(tonight: tonight).padding(.top, Space.l)
                }
            }
        }
    }

    private func had(_ tonight: Tonight) {
        busy = true
        Task {
            defer { busy = false }
            guard await journal.runPlan(MealPlanHad.self, .init(planID: tonight.planID, mealID: tonight.ref.id))?.outcome == .applied
            else { return }
            if await TonightRows.kitchenLeft(tonight, journal: journal) { line = MealWeekWords.kitchenLeft } else { done() }
        }
    }
}

/// Who cooks, one tap to swap, and the kitchen's use-first items.
struct TonightRows: View {
    let tonight: Tonight
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let partner = journal.partnerID {
                LinkRow("Cooking", value: cookWords, chevron: false) {
                    let next = tonight.cooks == [journal.uid] ? [partner] : [journal.uid]
                    Task { await journal.runPlan(MealPlanSetCook.self, .init(planID: tonight.planID, mealID: tonight.ref.id, cooks: next)) }
                }
            }
            if !tonight.useFirst.isEmpty {
                LinkRow("Use first", value: tonight.useFirst.map(\.item.name).joined(separator: ", ")) { navigator.open(.kitchen) }
            }
        }
    }

    private var cookWords: String {
        switch tonight.cooks.count {
        case 0: "Not set"
        case 1: journal.memberName(tonight.cooks[0])
        default: "Both of you"
        }
    }

    /// A household's mark needs the server: when the meal is logged and the stored plan still holds no mark, the
    /// kitchen was left.
    @MainActor static func kitchenLeft(_ tonight: Tonight, journal: JournalModel) async -> Bool {
        guard journal.shelfHome.shared, tonight.meal.leftover == nil, tonight.meal.made == nil,
            let shelves = try? await journal.runner.journal.foodShelves(),
            let doc = try? await shelves.doc(.mealPlans, id: tonight.planID), let plan = MealPlan.read(.object(doc.body))
        else { return false }
        return PlannedMealRef.find(tonight.ref.id, in: plan)?.meal.made == nil
    }
}
