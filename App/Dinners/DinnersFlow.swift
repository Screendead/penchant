import Actions
import Engine
import Kit
import Store
import SwiftUI

/// The dinners flow: who is eating, one dinner a page with Keep, the dinner time the first time, then the week on
/// one page with Add to calendar.
struct DinnersFlow: View {
    enum Step: Hashable {
        case eating
        case dinner(Int)
        case time
        case week
    }

    let week: DayKey
    var start: Step = .eating
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.dinnerCalendar) private var calendar
    @State private var step: Step?
    @State private var minute: Int?
    @State private var own: [BusySpan] = []
    @State private var cooks: [String: String] = [:]
    @State private var saved: [String: Set<String>] = [:]
    @State private var saving = false
    /// Read once when the flow opens, so answering the time page does not take it away.
    @State private var asksTime: Bool?

    private var plan: Shelved<MealPlan>? { journal.mealPlan(weekOf: week) }

    private var dinners: [(ref: PlannedMealRef, meal: PlannedMeal)] {
        plan.map { p in PlannedMealRef.all(in: p.value).filter { $0.ref.slot == .dinner && !$0.meal.childOnly } } ?? []
    }

    private var steps: [Step] {
        let time = (asksTime ?? (journal.dinnerMinute == nil)) || start == .time
        return [.eating] + dinners.indices.map(Step.dinner) + (time ? [.time] : []) + [.week]
    }

    var body: some View {
        let current = step ?? start
        FlowSteps(current) { shown in
            let at = steps.firstIndex(of: shown) ?? 0
            switch shown {
            case .eating: eating(at)
            case .dinner(let n): dinner(n, at)
            case .time: time(at)
            case .week: weekPage(at)
            }
        }
        .task(id: week.text) {
            if asksTime == nil { asksTime = journal.dinnerMinute == nil }
            if calendar.hasAccess { own = await calendar.busy(in: journal.weekInterval(week)) }
        }
        .keepsEveningSpans()
    }

    private func go(_ at: Int, by: Int) {
        let n = at + by
        if steps.indices.contains(n) { step = steps[n] } else if by < 0 { navigator.endFlow() }
    }

    private var leave: FlowAction { FlowAction("Close") { navigator.endFlow() } }

    private var eyebrow: String { "Dinners · " + DinnerWords.range(week, journal) }

    // MARK: Who is eating

    private func eating(_ at: Int) -> some View {
        let children = journal.eatingChildren
        let count = journal.tableMembers.count + children.count
        return FlowPage(
            count == 1 ? "Dinner for one" : "\(DinnerWords.count(count)) of you are eating", eyebrow: eyebrow, page: at, of: steps.count,
            leave: leave, primary: FlowAction("Next") { go(at, by: 1) }
        ) {
            VStack(alignment: .leading, spacing: Space.l) {
                AdaptiveRow(spacing: Space.xs) {
                    ForEach(journal.tableMembers.sorted { a, _ in a == journal.uid }, id: \.self) { Chip(journal.memberName($0)) }
                    ForEach(children, id: \.id) { child in Chip("\(child.value.name), \(journal.ageMonths(child.value.born) / 12)") }
                }
                ForEach(children.filter { ($0.value.ladder?.step ?? 0) > 0 }, id: \.id) { child in
                    DinnerCard {
                        Text("\(child.value.name)’s milk ladder: step \(child.value.ladder?.step ?? 0)").type(TypeScale.bodyL)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: One dinner

    private func dinner(_ n: Int, _ at: Int) -> some View {
        let item = dinners.indices.contains(n) ? dinners[n] : nil
        let day = item.flatMap { DayKey(parsing: $0.ref.day) } ?? week
        return FlowPage(
            item?.meal.name ?? "", eyebrow: DinnerWords.weekday(day, journal) + " · \(n + 1) of \(dinners.count)", page: at,
            of: steps.count, back: { go(at, by: -1) }, leave: leave, primary: FlowAction("Keep") { go(at, by: 1) }
        ) {
            if let item, let plan { DishDetail(planID: plan.id, ref: item.ref, meal: item.meal) }
        }
    }

    // MARK: The dinner time

    private func time(_ at: Int) -> some View {
        let value = minute ?? journal.dinnerTime
        return FlowPage(
            "What time is dinner?", page: at, of: steps.count, back: { go(at, by: -1) }, leave: leave,
            primary: FlowAction("Next") {
                Task {
                    if value != journal.dinnerMinute { await journal.run(DinnerSetTime.self, .init(minute: value)) }
                    go(at, by: 1)
                }
            }
        ) {
            TimeDial(minutes: Binding(get: { value }, set: { minute = $0 }))
        }
    }

    // MARK: The week

    private func weekPage(_ at: Int) -> some View {
        let days = plan.map { journal.dinnerWeek($0, own: own, cooks: cooks, saved: saved) } ?? []
        return FlowPage(
            "Dinner at \(DinnerWords.clock(journal.dinnerTime))", eyebrow: eyebrow, page: at, of: steps.count,
            back: { go(at, by: -1) }, leave: leave,
            primary: FlowAction("Add to calendar", enabled: !saving && !days.isEmpty) { finish(days, calendar: true) },
            secondary: FlowAction("Skip", enabled: !saving) { finish(days, calendar: false) }
        ) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(days) { day in DinnerDayRow(day: day, planID: plan?.id ?? "", cooks: $cooks, saved: $saved) }
            }
        }
    }

    private func finish(_ days: [DinnerDay], calendar wanted: Bool) {
        guard let plan else { return }
        saving = true
        Task {
            defer { saving = false }
            let extras = journal.mealExtras(planID: plan.id)
            let meals = days.map { day -> DinnersSave.Meal in
                let found = PlannedMealRef.find(day.id, in: plan.value)
                let atDinner = day.eating.map(\.block.startMs).min()
                return DinnersSave.Meal(
                    mealId: day.id, cook: day.cook, prepStart: day.prep.map { DinnerSchedule.clock($0.startMs, zone: journal.timeZone) },
                    prepMinutes: day.prep.map { Int(($0.endMs - $0.startMs) / 60_000) },
                    eaters: day.eating.filter { $0.block.startMs == atDinner }.map(\.eater.id),
                    saved: saved[day.id].map { $0.sorted() } ?? extras?[day.id]?.saved ?? [],
                    blocks: DinnerSchedule.blocks(day).map { .init(kind: $0.kind, who: $0.who, start: $0.startMs, end: $0.endMs) },
                    portions: found.map { journal.portions(of: $0.meal, extra: extras?[day.id]) } ?? [])
            }
            guard let receipt = await journal.run(DinnersSave.self, .init(planId: plan.id, meals: meals)), receipt.outcome == .applied
            else { return }
            if wanted, await calendar.requestAccess() {
                let hid: String? = if case .household(let h, _) = journal.shelfHome { h } else { nil }
                let want = days.flatMap { day in
                    DinnerSchedule.blocks(day).filter { $0.who == journal.uid }.map { block in
                        CalendarBlock(
                            link: RecipeLink(householdID: hid, planID: plan.id, mealID: day.id, kind: block.kind),
                            title: block.kind == .prep ? "Cook \(day.ref.name)" : day.ref.name, startMs: block.startMs, endMs: block.endMs)
                    }
                }
                try? await calendar.sync(want, planID: plan.id, within: journal.weekInterval(week))
            }
            navigator.endFlow()
        }
    }
}

/// A hairline box around something that needs to stand out on a page.
struct DinnerCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) { content }
            .padding(Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(.tile)
    }
}

/// One day of "The week": a plain row, or a card with one tap per answer when something needs one.
private struct DinnerDayRow: View {
    let day: DinnerDay
    let planID: String
    @Binding var cooks: [String: String]
    @Binding var saved: [String: Set<String>]
    @Environment(JournalModel.self) private var journal
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let date = DayKey(parsing: day.ref.day) ?? journal.today
        let lines = DinnerWords.lines(day, journal)
        let keptFor = day.eating.map(\.eater.id).filter { savedNow.contains($0) }
        if day.conflicts.isEmpty && keptFor.isEmpty {
            let layout =
                size.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.xxs))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Space.s))
            layout {
                Text(DinnerWords.weekday(date, journal, short: true)).type(TypeScale.monoM, .muted).frame(minWidth: 44, alignment: .leading)
                VStack(alignment: .leading, spacing: Space.xxs) {
                    Text(day.ref.name).type(TypeScale.rowTitle)
                    ForEach(lines, id: \.self) { Text($0).type(TypeScale.body, .muted) }
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, Space.m)
            .accessibilityElement(children: .combine)
        } else {
            DinnerCard {
                SectionHeading(DinnerWords.weekday(date, journal) + (day.conflicts.isEmpty ? "" : " · " + DinnerWords.why(day, journal)))
                Text(day.ref.name).type(TypeScale.rowTitle)
                ForEach(lines, id: \.self) { Text($0).type(TypeScale.body, .muted) }
                AdaptiveRow(spacing: Space.m) {
                    ForEach(DinnerWords.outMembers(day), id: \.self) { uid in
                        QuietButton(DinnerWords.portionWords(uid, on: false, journal), ink: .text) { change(uid, keep: true) }
                    }
                    ForEach(keptFor, id: \.self) { uid in
                        QuietButton(DinnerWords.portionWords(uid, on: true, journal), ink: .muted) { change(uid, keep: false) }
                    }
                    if let other = otherCook {
                        let name = journal.memberName(other)
                        QuietButton(name == "You" ? "You cook instead" : "\(name) cooks instead", ink: .text) { cooks[day.id] = other }
                    }
                }
                .padding(.top, Space.xs)
            }
            .padding(.vertical, Space.s)
        }
    }

    private var savedNow: Set<String> {
        saved[day.id] ?? Set(journal.mealExtras(planID: planID)?[day.id]?.saved ?? [])
    }

    private func change(_ uid: String, keep: Bool) {
        var next = savedNow
        if keep { next.insert(uid) } else { next.remove(uid) }
        saved[day.id] = next
    }

    /// The other member at home, offered on a highlighted day that has a cook.
    private var otherCook: String? {
        guard !day.conflicts.isEmpty, let cook = day.cook else { return nil }
        let out = DinnerWords.outMembers(day)
        return journal.tableMembers.first { m in m != cook && !out.contains(m) && day.eating.contains { $0.eater.id == m } }
    }
}

enum DinnerWords {
    static func count(_ n: Int) -> String { ["None", "One", "Two", "Three", "Four", "Five", "Six"][min(max(n, 0), 6)] }

    static func clock(_ minute: Int) -> String { String(format: "%02d:%02d", minute / 60, minute % 60) }

    @MainActor static func clock(ms: Int64, _ journal: JournalModel) -> String { DinnerSchedule.clock(ms, zone: journal.timeZone) }

    @MainActor static func weekday(_ day: DayKey, _ journal: JournalModel, short: Bool = false) -> String {
        var style = Date.FormatStyle(locale: journal.locale, timeZone: journal.timeZone).weekday(short ? .abbreviated : .wide)
        style.calendar = Calendar(identifier: .gregorian)
        return journal.days.start(of: day).addingTimeInterval(12 * 3600).formatted(style)
    }

    /// "14 to 20 December", or across a month "28 December to 3 January".
    @MainActor static func range(_ monday: DayKey, _ journal: JournalModel) -> String {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = journal.timeZone
        let a = journal.days.start(of: monday).addingTimeInterval(12 * 3600)
        let b = journal.days.start(of: monday.adding(days: 6)).addingTimeInterval(12 * 3600)
        var dayMonth = Date.FormatStyle(locale: journal.locale, timeZone: journal.timeZone).day().month(.wide)
        dayMonth.calendar = c
        var dayOnly = Date.FormatStyle(locale: journal.locale, timeZone: journal.timeZone).day()
        dayOnly.calendar = c
        let same = c.component(.month, from: a) == c.component(.month, from: b)
        return "\(a.formatted(same ? dayOnly : dayMonth)) to \(b.formatted(dayMonth))"
    }

    static func outMembers(_ day: DinnerDay) -> [String] {
        day.conflicts.compactMap { if case .out(let uid) = $0 { uid } else { nil } }
    }

    /// Who cooks and when, then who eats and when.
    @MainActor static func lines(_ day: DinnerDay, _ journal: JournalModel) -> [String] {
        var out: [String] = []
        if let cook = day.cook, let prep = day.prep {
            let name = journal.memberName(cook)
            out.append("\(name == "You" ? "You cook" : name + " cooks") \(clock(ms: prep.startMs, journal))")
        } else if day.conflicts.contains(.noPrepTime) {
            out.append("No one is free to cook")
        }
        for (start, eaters) in Dictionary(grouping: day.eating, by: \.block.startMs).sorted(by: { $0.key < $1.key }) {
            let order = [journal.uid] + journal.tableMembers.sorted()
            let names = eaters.sorted { (order.firstIndex(of: $0.eater.id) ?? 99) < (order.firstIndex(of: $1.eater.id) ?? 99) }
                .map { journal.memberName($0.eater.id) }
            let who = names == ["You"] ? "You eat" : names.count == 1 ? "\(names[0]) eats" : and(names) + " eat"
            out.append("\(who) \(clock(ms: start, journal))")
        }
        return out
    }

    @MainActor static func why(_ day: DinnerDay, _ journal: JournalModel) -> String {
        var parts = outMembers(day).map { uid in
            let name = journal.memberName(uid)
            return name == "You" ? "you are out" : "\(name) is out"
        }
        if day.conflicts.contains(.noPrepTime) { parts.append("no time to cook") }
        return parts.joined(separator: ", ")
    }

    @MainActor static func portionWords(_ uid: String, on: Bool, _ journal: JournalModel) -> String {
        let name = journal.memberName(uid)
        if on { return name == "You" ? "No portion for me" : "No portion for \(name)" }
        return name == "You" ? "Save me a portion" : "Save \(name) a portion"
    }

    static func and(_ names: [String]) -> String {
        names.count < 2 ? names.joined() : names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1]
    }
}

/// The one dinner time: asked once before the first week, and changed from Food settings or the household's page.
struct DinnerTimeFlow: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @State private var minute: Int?

    var body: some View {
        let value = minute ?? journal.dinnerTime
        FlowPage(
            "What time is dinner?", leave: FlowAction("Close") { navigator.endFlow() },
            primary: FlowAction("Save") {
                Task {
                    if value != journal.dinnerMinute { await journal.run(DinnerSetTime.self, .init(minute: value)) }
                    navigator.endFlow()
                }
            }
        ) {
            TimeDial(minutes: Binding(get: { value }, set: { minute = $0 }))
        }
    }
}

/// What a dinner shows, in the flow and on its recipe page: chips, figures per 100 g, each person's portion and the
/// reader's own portion. Portions are read as the planning phone stored them, never worked out again here.
struct DishDetail: View {
    let planID: String
    let ref: PlannedMealRef
    let meal: PlannedMeal
    @Environment(JournalModel.self) private var journal

    var body: some View {
        let extra = journal.mealExtras(planID: planID)?[ref.id]
        VStack(alignment: .leading, spacing: Space.xl) {
            if let tags = extra?.tags, !tags.isEmpty {
                AdaptiveRow(spacing: Space.xs) { ForEach(tags, id: \.self) { Chip($0) } }
            } else if let minutes = meal.minutes {
                AdaptiveRow(spacing: Space.xs) { Chip("\(minutes) min") }
            }
            if let per100 = extra.flatMap(Self.per100) {
                section(extra?.basis == .calculated ? "Per 100 g, calculated" : "Per 100 g, estimated") { figures(per100) }
            }
            if let portions = extra?.portions, !portions.isEmpty {
                section("Portions") {
                    FigureRow(items: ordered(portions).map { ("\(journal.number($0.grams)) g", journal.memberName($0.who)) })
                }
            }
            if let mine = yours(extra) { section("Your portion") { figures(mine) } }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func ordered(_ p: [(who: String, grams: Double)]) -> [(who: String, grams: Double)] {
        let order = journal.tableMembers.sorted { a, _ in a == journal.uid } + journal.children.map(\.id)
        return p.sorted { (order.firstIndex(of: $0.who) ?? 99, $0.who) < (order.firstIndex(of: $1.who) ?? 99, $1.who) }
    }

    /// The reader's own: their stored grams times the per-100 g figures, else their own servings of the plan's
    /// per-serving figures.
    private func yours(_ extra: MealExtra?) -> DishFigures? {
        if let per = extra.flatMap(Self.per100), let g = extra?.portions.first(where: { $0.who == journal.uid })?.grams {
            return per.scaled(g / 100)
        }
        guard let stored = meal.per else { return nil }
        let per = DishFigures(kcal: stored.kcal, proteinG: stored.proteinG, carbG: stored.carbG, fatG: stored.fatG)
        let servings = meal.portions.first { $0.uid == journal.uid }?.servings ?? (meal.portions.isEmpty ? 1 : 0)
        return servings > 0 ? per.scaled(servings) : nil
    }

    static func per100(_ e: MealExtra) -> DishFigures? {
        guard let o = e.per100, let kcal = o["kcal"]?.number, let p = o["proteinG"]?.number, let c = o["carbG"]?.number,
            let f = o["fatG"]?.number
        else { return nil }
        return DishFigures(kcal: kcal, proteinG: p, carbG: c, fatG: f)
    }

    private func figures(_ m: DishFigures) -> some View {
        FigureRow(items: [
            (journal.number(m.kcal.rounded()), "kcal"), ("\(journal.number(m.proteinG.rounded())) g", "protein"),
            ("\(journal.number(m.carbG.rounded())) g", "carbs"), ("\(journal.number(m.fatG.rounded())) g", "fat"),
        ])
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            SectionHeading(title)
            content()
        }
    }
}

/// Figures side by side, each over its word; stacked at the accessibility sizes.
private struct FigureRow: View {
    let items: [(String, String)]

    var body: some View {
        AdaptiveRow(spacing: Space.l) {
            ForEach(items.indices, id: \.self) { i in
                VStack(alignment: .leading, spacing: Space.xxs) {
                    Text(items[i].0).type(TypeScale.displayM).monospacedDigit()
                    Text(items[i].1).type(TypeScale.body, .muted)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// Energy and the three macros, as a dinner's pages show them.
struct DishFigures {
    var kcal, proteinG, carbG, fatG: Double

    func scaled(_ k: Double) -> DishFigures { DishFigures(kcal: kcal * k, proteinG: proteinG * k, carbG: carbG * k, fatG: fatG * k) }
}

/// A dish's ingredients, each amount at the right as a session's exercises have theirs, then its steps.
struct RecipeLines: View {
    let ingredients: [(name: String, amount: String)]
    /// `sameName`s the kitchen holds, each ticked.
    var held: Set<String> = []
    let steps: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            Pane {
                VStack(alignment: .leading, spacing: Space.s) {
                    ForEach(ingredients.indices, id: \.self) { i in
                        AdaptiveRow(spacing: Space.s) {
                            VStack(alignment: .leading, spacing: 0) {
                                Text(ingredients[i].name.capitalizedFirst).type(TypeScale.bodyL)
                                if held.contains(sameName(ingredients[i].name)) {
                                    Label("In your kitchen", systemImage: "checkmark").type(TypeScale.bodyS, .muted)
                                }
                            }
                            Spacer(minLength: 0)
                            Text(ingredients[i].amount).type(TypeScale.bodyL, .muted)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            Pane {
                VStack(alignment: .leading, spacing: Space.s) {
                    ForEach(steps.indices, id: \.self) { n in
                        HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                            Text("\(n + 1)").type(TypeScale.monoM, .muted)
                            Text(steps[n]).type(TypeScale.bodyL)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "200 g"; "2" for things counted.
    static func amount(_ number: String, _ unit: String) -> String { unit == "item" ? number : "\(number) \(unit)" }
}

/// One planned meal: its chips, figures and portions, "I had this" on today's, the ingredients with what the kitchen
/// holds ticked, and the steps; leftovers show the meal they were cooked as. A calendar block's link opens it; a phone
/// that cannot open the plan says so.
struct RecipeScreen: View {
    let planID: String
    let mealID: String
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(ConversationModel.self) private var conversation

    var body: some View {
        Page("Meals", back: { navigator.back() }) {
            if let plan = journal.mealPlan(id: planID), let found = found(in: plan.value) {
                let meal = found.meal, cooked = plan.value.cookedOf(meal)
                SectionHeading("\(MealWeekWords.when(meal)) · \(journal.longDayWords(DayKey(parsing: found.ref.day) ?? journal.today))")
                    .padding(.top, Space.l)
                Text(meal.name).type(TypeScale.displayXL).accessibilityAddTraits(.isHeader).padding(.top, Space.s)
                ForEach([MealWeekWords.leftover(meal, in: plan.value, journal: journal), MealWeekWords.children(meal, journal: journal)].compactMap { $0 }, id: \.self) {
                    Text($0).type(TypeScale.body, .muted).padding(.top, Space.xs)
                }
                if let source = source(found, in: plan.value) {
                    DishDetail(planID: planID, ref: source.ref, meal: source.meal).padding(.top, Space.l)
                }
                if HadThis.shows(meal, in: plan.value, day: found.ref.day, journal: journal) {
                    HadThis(plan: plan.value, planID: planID, ref: found.ref, meal: meal, large: true).padding(.top, Space.xl)
                }
                if let cooked {
                    let servings = cooked.servings ?? 1
                    SectionHeading(servings == 1 ? "Ingredients" : "Ingredients for \(servings) servings").padding(.top, Space.xxl).padding(.bottom, Space.s)
                    RecipeLines(
                        ingredients: cooked.ingredients.map { ($0.name, RecipeLines.amount(journal.number($0.amount), $0.unit.rawValue)) },
                        held: Set(journal.kitchen.map { sameName($0.item.name) }), steps: cooked.steps
                    )
                }
                RowGroup {
                    if let day = DayKey(parsing: found.ref.day), day >= journal.today, meal.leftover == nil, !meal.childOnly {
                        LinkRow("Change") { navigator.start(.planSlot(day: day, slot: meal.slot.rawValue)) }
                    }
                    LinkRow("Tell my coach") { tellCoach(meal, in: plan.value, day: found.ref.day) }
                }
            } else {
                Text("This recipe is not shared with you").type(TypeScale.displayL).padding(.top, Space.l)
            }
        }
    }

    /// The meal opened, or the one now in its place: a meal's id holds its name, so "Change" gives it another.
    private func found(in plan: MealPlan) -> (ref: PlannedMealRef, meal: PlannedMeal)? {
        if let same = PlannedMealRef.find(mealID, in: plan) { return same }
        let place = mealID.split(separator: ".").dropLast()
        let there = PlannedMealRef.all(in: plan).filter { $0.ref.id.split(separator: ".").dropLast() == place }
        return there.count == 1 ? there.first : nil
    }

    /// The meal the figures and grams are kept on, with this one's own portions.
    private func source(_ found: (ref: PlannedMealRef, meal: PlannedMeal), in plan: MealPlan) -> (ref: PlannedMealRef, meal: PlannedMeal)? {
        guard let from = found.meal.leftover else { return found }
        guard var meal = plan.cookedOf(found.meal) else { return nil }
        let ref = PlannedMealRef(week: plan.weekStart, day: from, slot: meal.slot, name: meal.name)
        meal.portions = found.meal.portions
        meal.children = found.meal.children
        meal.childOnly = found.meal.childOnly
        return (ref, meal)
    }

    /// The composer opened with it written out, saying what is logged and out of the kitchen so neither is done again.
    private func tellCoach(_ meal: PlannedMeal, in plan: MealPlan, day: String) {
        let logged = DayKey(parsing: day).flatMap { meal.had(on: $0, in: journal.meals) } != nil
        let again = plan.cookedOf(meal)?.slot == meal.slot && (meal.slot == .breakfast || meal.slot == .snack)
        let done =
            switch (logged, meal.made != nil) {
            case (true, true): " It’s logged and out of the kitchen already."
            case (true, false): " It’s logged already."
            case (false, true): " It’s out of the kitchen already."
            case (false, false): ""
            }
        conversation.draft = "I had \(meal.name) for \(meal.slot.rawValue) from my plan\(meal.leftover == nil || again ? "" : " (leftovers)").\(done)"
        navigator.openCoach(.typing)
    }
}
