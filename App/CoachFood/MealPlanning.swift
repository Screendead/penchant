import Actions
import CoachPhone
import Engine
import Foundation
import Kit
import Store
import SwiftUI

/// Week planning by the coach: the server plans one day a turn, and the phone asks for each next day itself. The
/// days asked for and each proposal waiting for a tap are kept sealed on this phone, so a card still answers after the
/// app was put away; one for a day that has passed is dropped.
@MainActor enum MealPlanning {
    enum Held: Codable {
        /// One day's dishes, a slot each.
        case day(DayKey, [MealPlanEditMeal.Input])
        case child(ChildDraft.Input)
    }

    private struct Kept: Codable {
        var waiting: [String: Held]
        var days: [DayKey]?
    }

    static var waiting: [String: Held] = [:] { didSet { keep() } }
    /// The days the person asked for, from the latest `mealDays` block or the Week page; nil when no plan is under way.
    static var days: [DayKey]? { didSet { keep() } }
    private static var file: SealedDeviceFile?

    /// This journal's own, as its conversation opens; another account's never carry over.
    static func open(_ journal: JournalModel) {
        guard let own = journal.deviceFile(.mealPlanning) else { return }
        file = nil
        let kept = own.read(Kept.self)
        waiting = (kept?.waiting ?? [:]).filter { if case .day(let day, _) = $0.value { day >= journal.today } else { true } }
        days = kept?.days?.filter { $0 >= journal.today }
        file = own
    }

    private static func keep() { file?.write(Kept(waiting: waiting, days: days)) }

    static func isDay(_ id: String) -> Bool { if case .day? = waiting[id] { true } else { false } }

    static func hold(_ held: Held) -> String {
        let id = UUID().uuidString
        waiting[id] = held
        return id
    }

    /// The first asked-for day after `day` with no dinner yet.
    static func next(after day: DayKey, journal: JournalModel) -> DayKey? {
        (days ?? []).first { $0 > day && !planned($0, journal: journal) }
    }

    /// A dinner on the plan, or a typed name waiting for its recipe.
    static func planned(_ day: DayKey, journal: JournalModel) -> Bool {
        journal.mealPlan(weekOf: day).flatMap { MealWeekWords.dinner(on: day, in: $0.value) } != nil
            || journal.typedDinners.on(day, slot: MealSlot.dinner.rawValue).map { $0.refused == nil } == true
    }

    /// The days of `weeks` (their Mondays) with no dinner yet: the Week page's "Plan with the coach". Tonight is one
    /// until something is eaten after 17:00, or 21:00 has gone.
    static func open(_ weeks: [DayKey], journal: JournalModel) -> [DayKey] {
        let today = journal.today
        let eaten = journal.meals.contains { $0.meal.day == today.text && ($0.meal.time ?? "") >= "17:00" }
        let first = eaten || journal.clock() >= journal.days.instant(today, minute: 21 * 60) ? today.adding(days: 1) : today
        return weeks.flatMap { monday in (0..<7).map { monday.adding(days: $0) } }
            .filter { $0 >= first && !planned($0, journal: journal) }
    }

    static func slotWords(_ slots: [String]) -> String {
        let names = slots.isEmpty ? ["dinner"] : slots
        return names.count == 1 ? names[0] : names.dropLast().joined(separator: ", ") + " and " + names.last!
    }

    /// The words of the turn that asks for one day: what the thread shows and what the coach reads.
    static func ask(_ day: DayKey, slots: [String], another: Bool, journal: JournalModel) -> String {
        let when = journal.longDayWords(day)
        return another ? "Another idea for \(slotWords(slots)) on \(when)." : "Plan \(slotWords(slots)) for \(when)."
    }

    static func label(_ day: DayKey, slots: [String], journal: JournalModel) -> String {
        let weekday = journal.longDayWords(day).split(separator: " ").first.map(String.init) ?? day.text
        return "Look at \(weekday)'s \(slotWords(slots))"
    }
}

extension ConversationModel {
    /// Asks the coach for one day of the plan, as the person's own words in the thread.
    func planDay(_ words: String) async {
        let id = append(.person, [CoachBlock(.text(words))])
        await askClaude(id, ability: .talk, trigger: .planDay)
    }

    /// Saves a proposed day and asks for the next one wanted. Nil when it was kept, else why not.
    func keepPlanDay(_ id: String) async -> String? {
        guard case .day(let day, let inputs)? = MealPlanning.waiting[id] else { return "This plan isn't waiting any more." }
        for input in inputs {
            let box = PlanRefusalBox()
            let check = journal.planCheckInput()
            let receipt = await journal.runPlan(MealPlanEditMeal.self, input) { [journal] ctx in
                journal.foodContext(&ctx)
                ctx.mealPlanCheck = { plan, _, byHand, extras in
                    var i = check
                    i.byHand = byHand
                    i.extras = extras
                    let r = PlanCheck.refusal(plan, i)
                    box.set(r)
                    return r?.code
                }
            }
            guard receipt?.outcome == .applied else {
                return box.value.flatMap { PlanCheck.words($0, childName: { id in journal.children.first { $0.id == id }?.value.name }) }
                    ?? receipt?.words ?? TalkReply.notSaved
            }
        }
        settlePlanDay(id, "\(inputs.map(\.dish.name).joined(separator: ", "))\n\(journal.longDayWords(day))")
        if let next = MealPlanning.next(after: day, journal: journal) {
            Task { await planDay(MealPlanning.ask(next, slots: inputs.map(\.slot), another: false, journal: journal)) }
        } else {
            MealPlanning.days = nil
        }
        return nil
    }

    func anotherPlanDay(_ id: String) {
        guard case .day(let day, let inputs)? = MealPlanning.waiting[id] else { return }
        settlePlanDay(id, "Not \(inputs.map(\.dish.name).joined(separator: ", "))")
        Task { await planDay(MealPlanning.ask(day, slots: inputs.map(\.slot), another: true, journal: journal)) }
    }

    /// The day's card gives way to what was decided.
    private func settlePlanDay(_ id: String, _ words: String) {
        MealPlanning.waiting[id] = nil
        for block in messages.flatMap(\.blocks) {
            if case .link(_, .flow(.planDay(id)), _) = block.kind {
                replace(block.id, with: .receipt(words: words, undo: nil, refused: false), did: ProposedAction(tool: MealPlanEditMeal.id.rawValue, input: .null))
            }
        }
    }
}

/// One planned day the coach proposed, a page: the dish, its chips and figures, `Keep` or "Another idea". Keep saves
/// it through `mealPlan.editMeal` and asks for the next day.
struct PlanDayFlow: View {
    let id: String
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(ConversationModel.self) private var conversation
    @State private var busy = false
    @State private var refused: String?

    var body: some View {
        let close = FlowAction("Close") { navigator.endFlow() }
        switch MealPlanning.waiting[id] {
        case .day(let day, let inputs)?:
            if let first = inputs.first {
                FlowPage(
                    first.dish.name, eyebrow: journal.longDayWords(day), leave: close,
                    primary: FlowAction("Keep", enabled: !busy) { keep() },
                    secondary: FlowAction("Another idea", enabled: !busy) {
                        navigator.endFlow()
                        conversation.anotherPlanDay(id)
                    }
                ) {
                    PlanDayDishes(inputs: inputs, refused: refused)
                }
            } else {
                FlowPage("This plan isn't waiting any more", leave: close)
            }
        case .child(let input)?:
            FlowPage(
                input.name ?? journal.children.first { $0.id == input.childId }?.value.name ?? "A child", eyebrow: "Child",
                leave: close, primary: FlowAction("Save it", enabled: !busy) { saveChild(input) }
            ) {
                VStack(alignment: .leading, spacing: 0) {
                    if let born = input.born.flatMap(DayKey.init(parsing:)) { LinkRow("Born", value: journal.dayWords(born), chevron: false) {} }
                    if let texture = input.texture { LinkRow("Texture", value: texture.capitalized, chevron: false) {} }
                    if let dislikes = input.dislikes { LinkRow("Dislikes", value: dislikes, chevron: false) {} }
                    if let notes = input.notes { LinkRow("Notes", value: notes, chevron: false) {} }
                    if let refused { Text(refused).type(TypeScale.body, .danger).padding(.top, Space.s) }
                }
            }
        case nil:
            FlowPage("This plan isn't waiting any more", leave: close)
        }
    }

    private func keep() {
        busy = true
        Task {
            refused = await conversation.keepPlanDay(id)
            busy = false
            if refused == nil { navigator.endFlow() }
        }
    }

    private func saveChild(_ input: ChildDraft.Input) {
        busy = true
        Task {
            defer { busy = false }
            let receipt = await journal.run(ChildDraft.self, input, via: .coach, confirmed: true)
            if receipt?.outcome == .applied {
                MealPlanning.waiting[id] = nil
                navigator.endFlow()
            } else {
                refused = receipt?.words ?? "That wasn't saved. Try it again."
            }
        }
    }
}

/// A proposed day's dishes: chips for time and servings, one serving's figures, the ingredients and steps.
struct PlanDayDishes: View {
    let inputs: [MealPlanEditMeal.Input]
    let refused: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            ForEach(Array(inputs.enumerated()), id: \.offset) { index, input in
                let dish = input.dish
                VStack(alignment: .leading, spacing: Space.s) {
                    if index > 0 || inputs.count > 1 {
                        Text(index == 0 ? input.slot.capitalized : "\(input.slot.capitalized): \(dish.name)")
                            .type(TrainType.eyebrow, .muted).textCase(.uppercase)
                    }
                    HStack(spacing: Space.s) {
                        Chip("\(dish.minutes) min")
                        Chip(dish.servings == 1 ? "Serves 1" : "Serves \(dish.servings)")
                    }
                    Text(Self.figures(dish)).type(TypeScale.body, .muted)
                    RecipeLines(
                        ingredients: dish.ingredients.map { ($0.name, RecipeLines.amount(Self.amount($0.amount), $0.unit)) }, steps: dish.steps
                    )
                    .padding(.top, Space.s)
                }
            }
            if let refused { Text(refused).type(TypeScale.body, .danger) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "550 kcal · 38 g protein a serving".
    static func figures(_ dish: MealPlanEditMeal.Dish) -> String {
        let kcal = Int((dish.per["kcal"] ?? 0).rounded())
        let protein = Int((dish.per["proteinG"] ?? 0).rounded())
        return "\(kcal) kcal · \(protein) g protein a serving"
    }

    static func amount(_ v: Double) -> String { v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v) }
}
