import Actions
import CoachPhone
import Engine
import Kit
import Store
import SwiftUI

/// Food › Week: every planned meal, today's first, each day against its energy target and the protein aim; next week's on
/// its own side once this one is nearly done or it holds a plan.
struct MealWeekScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(ConversationModel.self) private var conversation
    /// The Monday picked; nil until one is.
    @State private var picked: DayKey?

    var body: some View {
        Page("Food", back: { navigator.back() }) {
            let weeks = weeks
            let monday = picked.flatMap { weeks.contains($0) ? $0 : nil } ?? opening(weeks)
            let plan = journal.mealPlan(weekOf: monday)
            let open = MealPlanning.open([monday], journal: journal)
            let planWithCoach = {
                guard let first = open.first else { return }
                MealPlanning.days = open
                navigator.openCoach()
                Task { await conversation.planDay(MealPlanning.ask(first, slots: [], another: false, journal: journal)) }
            }
            Text("Meals").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            if weeks.count > 1 { WeekChoice(weeks: weeks, shown: monday) { picked = $0 }.padding(.top, Space.l) }
            if plan == nil, !open.isEmpty { PrimaryButton("Plan with the coach", action: planWithCoach).padding(.top, Space.xl) }
            ForEach(runs(days(monday, plan?.value), of: plan?.value), id: \.self) { run in
                if let plan, plan.value.day(run[0]) != nil {
                    PlannedDay(day: run[0], plan: plan)
                } else {
                    RowGroup { ForEach(run, id: \.self) { day in DinnerRow(day: day, lead: MealWeekWords.weekdays[day.weekdayIndex]) } }
                }
            }
            RowGroup {
                if plan != nil, !open.isEmpty { LinkRow("Plan with the coach", action: planWithCoach) }
                LinkRow("Shopping", value: toBuy(monday)) { navigator.open(.shopping) }
                LinkRow("Kitchen", value: things(journal.kitchen.count)) { navigator.open(.kitchen) }
                if let plan, PlannedMealRef.all(in: plan.value).contains(where: { $0.meal.slot == .dinner && !$0.meal.childOnly }) {
                    LinkRow("Who cooks and when") { navigator.start(.dinners(week: monday)) }
                }
            }
        }
    }

    /// Next week joins on Friday, when people shop for it, or as soon as it holds a plan.
    private var weeks: [DayKey] {
        let monday = journal.today.monday
        let next = monday.adding(days: 7)
        return journal.today.weekdayIndex >= 4 || journal.mealPlan(weekOf: next) != nil ? [monday, next] : [monday]
    }

    private func opening(_ weeks: [DayKey]) -> DayKey {
        weeks.count > 1 && journal.mealPlan(weekOf: weeks[0]) == nil && journal.mealPlan(weekOf: weeks[1]) != nil ? weeks[1] : weeks[0]
    }

    /// Today first, then the rest of the week in order. A past day with nothing planned is left out.
    private func days(_ monday: DayKey, _ plan: MealPlan?) -> [DayKey] {
        let today = journal.today
        let all = (0..<7).map { monday.adding(days: $0) }.filter { $0 >= today || plan?.day($0) != nil }
        return all.filter { $0 == today } + all.filter { $0 != today }
    }

    /// The days as their cards: a planned one alone, those in a row with nothing planned together.
    private func runs(_ days: [DayKey], of plan: MealPlan?) -> [[DayKey]] {
        days.reduce(into: []) { runs, day in
            if plan?.day(day) == nil, let last = runs.last, plan?.day(last[0]) == nil { runs[runs.count - 1].append(day) } else { runs.append([day]) }
        }
    }

    private func toBuy(_ monday: DayKey) -> String? {
        guard journal.mealPlan(weekOf: monday) != nil else { return nil }
        let n = journal.shoppingList(weekOf: monday).buy.filter { !$0.ticked }.count
        return n == 0 ? "Nothing to buy" : "\(things(n)) to buy"
    }

    private func things(_ n: Int) -> String { n == 1 ? "1 thing" : "\(n) things" }
}

/// This week or next.
struct WeekChoice: View {
    let weeks: [DayKey]
    let shown: DayKey
    let choose: (DayKey) -> Void

    var body: some View {
        Segments("Week", weeks.enumerated().map { .init($1, $0 == 0 ? "This week" : "Next week") }, selected: shown, choose: choose)
    }
}

/// One planned day: its energy against its target and its protein against the aim, then its meals. A past day's meals stay
/// folded until asked for; one still to come with no dinner takes one.
private struct PlannedDay: View {
    let day: DayKey
    let plan: Shelved<MealPlan>
    @Environment(JournalModel.self) private var journal
    @State private var unfolded = false

    var body: some View {
        let past = day < journal.today
        let refs = PlannedMealRef.all(in: plan.value).filter { $0.ref.day == day.text }
        RowGroup(day == journal.today ? "Today" : journal.longDayWords(day)) {
            if let planned = plan.value.day(day) { DayFigures(plan: plan.value, day: planned) }
            if past, !unfolded {
                LinkRow("Show its \(refs.count) \(refs.count == 1 ? "meal" : "meals")", ink: .muted, chevron: false) { unfolded = true }
            } else {
                ForEach(refs, id: \.ref) { item in PlannedMealRow(plan: plan, ref: item.ref, meal: item.meal) }
            }
            if !past, MealWeekWords.dinner(on: day, in: plan.value) == nil { DinnerRow(day: day) }
        }
    }
}

/// A day with no dinner yet: one can be added, or the name typed for it is waiting for its recipe.
private struct DinnerRow: View {
    let day: DayKey
    var lead: String?
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        let typed = journal.typedDinners.on(day, slot: MealSlot.dinner.rawValue)
        LinkRow(
            typed?.name ?? "Add a dinner", lead: lead, value: typed.map { MealWeekWords.value($0, offline: journal.typedDinners.offline) },
            ink: typed == nil ? .muted : .text
        ) { navigator.start(.planSlot(day: day, slot: MealSlot.dinner.rawValue)) }
        .accessibilityLabel(typed?.name ?? "\(journal.longDayWords(day)), no dinner, add one")
    }
}

/// "~1,840 of 2,200 kcal" and "~142 g protein · aim 135 to 155 g", with the energy as a bar.
private struct DayFigures: View {
    let plan: MealPlan
    let day: PlanDay
    @Environment(JournalModel.self) private var journal

    var body: some View {
        let total = plan.total(of: day), target = plan.target(of: day)
        let aim = ProteinDay(food: journal.foodDay(journal.today), aim: journal.mealGuide.aim).aimWords
        VStack(alignment: .leading, spacing: Space.xs) {
            Text("\(HadWords.estimate(total.kcal, journal)) of \(journal.number(Double(target))) kcal").type(TypeScale.rowTitle)
            ShareBar(share: target == 0 ? 0 : total.kcal / Double(target))
            Text("\(HadWords.estimate(total.proteinG, journal)) g protein · aim \(aim)").type(TypeScale.bodyS, .muted)
                .fixedSize(horizontal: false, vertical: true)
            if let why = day.offTarget {
                Text("Not held to the targets: \(why)").type(TypeScale.bodyS, .muted).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .rowRule()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            [
                "About \(journal.number(total.kcal.rounded())) of \(target) kilocalories",
                "about \(journal.number(total.proteinG.rounded())) grams of protein, aim \(aim)",
                day.offTarget.map { "Not held to the targets: \($0)" },
            ].compactMap { $0 }.joined(separator: ", "))
    }
}

/// A planned meal: when, its name, its figures; a tap opens its recipe. Today's carry "I had this", or when it was had.
private struct PlannedMealRow: View {
    let plan: Shelved<MealPlan>
    let ref: PlannedMealRef
    let meal: PlannedMeal
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        let today = HadThis.shows(meal, in: plan.value, day: ref.day, journal: journal)
        VStack(alignment: .leading, spacing: 0) {
            Button { navigator.open(.recipe(planID: plan.id, mealID: ref.id)) } label: {
                HStack(spacing: Space.s) {
                    VStack(alignment: .leading, spacing: Space.xxs) {
                        Text(MealWeekWords.when(meal)).type(TypeScale.monoM, .muted)
                        Text(meal.name).type(TypeScale.cardRow).multilineTextAlignment(.leading)
                        if let detail = MealWeekWords.detail(meal, in: plan.value, journal: journal) {
                            Text(detail).type(TypeScale.bodyS, .muted).multilineTextAlignment(.leading)
                        }
                        if let children = MealWeekWords.children(meal, journal: journal) {
                            Text(children).type(TypeScale.bodyS, .muted).multilineTextAlignment(.leading)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                .padding(.top, Space.m)
                .padding(.bottom, today ? Space.xs : Space.m)
            }
            .rowPress()
            .accessibilityElement(children: .combine)
            .accessibilityHint("Shows the recipe")
            if today {
                HadThis(plan: plan.value, planID: plan.id, ref: ref, meal: meal).padding(.bottom, Space.m)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .rowRule()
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

    static func slot(_ s: MealSlot) -> String { s.rawValue.capitalizedFirst }

    /// "19:00 · Dinner".
    static func when(_ meal: PlannedMeal) -> String { [meal.time, slot(meal.slot)].compactMap { $0 }.joined(separator: " · ") }

    /// "Leftovers from Monday’s dinner · ~620 kcal · ~42 g protein · 30 min".
    @MainActor static func detail(_ meal: PlannedMeal, in plan: MealPlan, journal: JournalModel) -> String? {
        let parts = [
            leftover(meal, in: plan, journal: journal),
            plan.cookedOf(meal)?.per.map { "\(HadWords.estimate($0.kcal, journal)) kcal · \(HadWords.estimate($0.proteinG, journal)) g protein" },
            meal.minutes.map { "\($0) min" },
        ].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// "Leftovers from Monday’s dinner"; a breakfast or snack made for several days is "Same as Monday’s breakfast".
    @MainActor static func leftover(_ meal: PlannedMeal, in plan: MealPlan, journal: JournalModel) -> String? {
        guard let from = meal.leftover.flatMap(DayKey.init(parsing:)) else { return nil }
        let day = DinnerWords.weekday(from, journal)
        guard let cooked = plan.cookedOf(meal) else { return "Leftovers from \(day)" }
        let again = cooked.slot == meal.slot && (meal.slot == .breakfast || meal.slot == .snack)
        return "\(again ? "Same as" : "Leftovers from") \(day)’s \(cooked.slot.rawValue)"
    }

    /// "Sam: ¼ serving"; "Only the children" leads a meal the grown-ups don't eat.
    @MainActor static func children(_ meal: PlannedMeal, journal: JournalModel) -> String? {
        let parts = meal.children.compactMap { c in
            journal.children.first { $0.id == c.id }.map { "\($0.value.name): \(HadWords.servings(c.servings))" }
        }
        guard !parts.isEmpty else { return nil }
        return ((meal.childOnly ? ["Only the children"] : []) + parts).joined(separator: " · ")
    }

    /// A typed name not on the plan yet.
    static func value(_ typed: TypedDinner, offline: Bool) -> String {
        if typed.refused != nil { return "Not added" }
        return offline ? "Offline" : "Writing the recipe"
    }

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
                    SectionHeading("Dishes you've had").padding(.bottom, Space.xs)
                    ForEach(dishes) { dish in
                        ChoiceRow(dish.meal.name) { pick(dish, replacing: replacing) }.disabled(saving)
                    }
                }
                SectionHeading("Type a name").padding(.top, Space.l).padding(.bottom, Space.xs)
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
    @State private var busy = false

    var body: some View {
        let tonight = journal.tonight
        FlowPage(
            tonight?.meal.name ?? "Nothing planned", eyebrow: "Tonight", page: step?.page ?? 0, of: step?.pages ?? 1,
            back: step?.back, leave: WalkThroughStep.leave(step, done: done),
            secondary: step?.more
        ) {
            VStack(alignment: .leading, spacing: ChoiceRow.gap) {
                if let tonight {
                    if tonight.waits { ChoiceRow("I had this") { had(tonight) }.disabled(busy) }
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
            if await journal.hadPlanned(tonight.ref, planID: tonight.planID) { done() }
        }
    }
}

/// Who cooks, one tap to swap, and the kitchen's use-first items.
struct TonightRows: View {
    let tonight: Tonight
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        RowCard {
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
}
