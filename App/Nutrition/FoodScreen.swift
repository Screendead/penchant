import Actions
import Engine
import Kit
import Store
import SwiftUI

extension JournalModel {
    var foodAnswers: FoodAnswers {
        let profile = trainingProfile
        return FoodAnswers.of(
            appState.intake, weighIns: weighIns.map(\.weighIn), profileKg: profile?.bodyKg,
            birthYear: profile.map { Int($0.birthYear) }, now: clock())
    }

    var mealGuide: MealGuide {
        MealGuide.of(
            foodAnswers, strengthDay: strengthToday,
            planKcal: (HouseholdSummary.planKcal(mealPlans.map(\.value), uid: uid)
                ?? (shelfHome.shared ? nil : mealPlans.first?.value.kcal)).map(Int.init))
    }

    /// The guide's goal, else the reference intake for a vitamin or mineral.
    func nutrientGoal(_ n: Nutrient) -> NutrientGoal? { nutrientGoals([n])[n] }

    func nutrientGoals(_ nutrients: [Nutrient]) -> [Nutrient: NutrientGoal] {
        let goals = mealGuide.goals, answers = foodAnswers
        return Dictionary(
            uniqueKeysWithValues: nutrients.compactMap { n in
                (goals.first { $0.nutrient == n } ?? NutrientGoal.reference(n, for: answers)).map { (n, $0) }
            })
    }

    /// The day's caffeine from its meals and from the habits that have a caffeine strength; nil with neither.
    func caffeineMg(on day: DayKey) -> Double? {
        withHabits(.caffeineMg, food: foodDay(day).totals[.caffeineMg], entries: entries(on: day))
    }

    /// The day's alcohol in UK units, from its meals and from the habits measured in them; nil with neither.
    func alcoholUnits(on day: DayKey) -> Double? {
        withHabits(.alcoholG, food: foodDay(day).totals[.alcoholG], entries: entries(on: day))
    }

    /// A day's figure for `n` with what the habits logged that day add: milligrams of caffeine, UK units of alcohol.
    /// Food alone gives every other nutrient.
    func withHabits(_ n: Nutrient, food: Double?, entries: [Entry]) -> Double? {
        guard n == .caffeineMg || n == .alcoholG else { return food }
        let unit: StrengthUnit = n == .caffeineMg ? .mg : .ukUnit
        var total = n == .caffeineMg ? food : food.map { $0 / FigureStrength.gramsPerUkUnit }
        for entry in entries {
            // A drink logged as food has its figure there already.
            if self.food(of: entry.id)?.item.nutrients.values[n] != nil { continue }
            guard let strength = habit(entry.viceID)?.strength, strength.unit == unit,
                let amount = FigureStrength(strength).of(HabitUse(entry: entry))
            else { continue }
            total = (total ?? 0) + amount
        }
        return total
    }

    private var strengthToday: Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let now = clock()
        if sessionLogs.contains(where: { doneOn($0) == today && $0.served?.spec.kind == .strength }) { return true }
        return scheduled(count: 1).contains { $0.plan.kind == .strength && calendar.isDate($0.at, inSameDayAs: now) }
    }

    /// The day's timed meals as dots and its logged sessions as arcs, for the dial's rim.
    func rimMarks(on day: DayKey) -> [RimMark] {
        var out: [RimMark] = []
        // A drink's entry has its bead already.
        for (id, meal) in meals where meal.day == day.text && (meal.items.isEmpty || !meal.items.allSatisfy(\.isCounted)) {
            guard let time = meal.time, let minute = Self.minute(time) else { continue }
            out.append(RimMark(id: "meal-\(id)", minute: minute, label: "\(meal.text), \(time)"))
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        for log in sessionLogs where doneOn(log) == day && log.outcome != .skipped {
            guard let ms = log.startedAtMs ?? log.loggedAtMs else { continue }
            let start = Date(timeIntervalSince1970: Double(ms) / 1000)
            let parts = calendar.dateComponents([.hour, .minute], from: start)
            let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            let minutes = max(countedMinutes(log), 1)
            out.append(RimMark(
                id: "session-\(log.id)", minute: minute, minutes: minutes, done: log.outcome == .done,
                label: "Session at \(timeWords(start)), \(minutes) minute\(minutes == 1 ? "" : "s"), \(log.outcome == .done ? "done" : "partly done")"))
        }
        return out
    }

    private static func minute(_ hhmm: String) -> Int? {
        let p = hhmm.split(separator: ":").compactMap { Int($0) }
        guard p.count == 2, (0..<24).contains(p[0]), (0..<60).contains(p[1]) else { return nil }
        return p[0] * 60 + p[1]
    }
}

/// A day's food: its protein and energy, its meals on the line and as rows, then every other figure someone gave, each
/// against its goal.
struct FoodDayScreen: View {
    @State private var day: DayKey
    @State private var picking = false
    /// The meals before the window the phone holds open, read once a day before it is shown.
    @State private var older: [(id: String, meal: Meal)]?
    @State private var olderFigures: FoodPast?
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    /// How far back the day goes, as the older app's log does.
    static let days = 100

    init(day: DayKey) { _day = State(initialValue: day) }

    private var first: DayKey { journal.today.adding(days: 1 - Self.days) }
    private var held: Bool { journal.windowHolds(day) }

    var body: some View {
        let logged = held ? journal.meals : older ?? []
        let food = held ? journal.foodDay(day) : FoodDay.of(logged.map(\.meal), day: day)
        let ids = Dictionary(logged.filter { $0.meal.day == day.text }.map { ($0.meal.atMs, $0.id) }, uniquingKeysWith: { a, _ in a })
        Page("Food", back: { navigator.back() }) {
            HStack(spacing: Space.xs) {
                Button { picking = true } label: {
                    HStack(spacing: Space.xs) {
                        Text(day == journal.today ? "Today" : journal.dayWords(day)).type(TypeScale.displayXL).lineLimit(1).minimumScaleFactor(0.6)
                        AppIcon(.back, size: Space.m).rotationEffect(.degrees(-90))
                    }
                    .frame(maxWidth: .infinity, minHeight: Sizes.hitTarget, alignment: .leading).contentShape(Rectangle())
                }
                .buttonStyle(SkinPress(.glyph))
                .accessibilityLabel(day == journal.today ? "Today" : journal.longDayWords(day))
                .accessibilityAddTraits(.isHeader)
                .accessibilityHint("Pick a day")
                DayArrow(forward: false) { day = day.adding(days: -1) }.disabled(day <= first).opacity(day <= first ? 0.3 : 1)
                DayArrow(forward: true) { day = day.adding(days: 1) }.disabled(day >= journal.today).opacity(day >= journal.today ? 0.3 : 1)
            }
            Button { navigator.open(.nutritionGoals) } label: {
                FoodToday(food: food, guide: journal.mealGuide, day: day, caffeine: held ? nil : olderFigures?.figures[day]?[.caffeineMg])
                    .padding(Space.l).frame(maxWidth: .infinity, alignment: .leading).card(.pane)
            }
            .buttonStyle(SkinPress(.card))
            .accessibilityHint("Goals")
            .padding(.top, Space.m)
            FoodDayStrip(meals: food.meals, now: day == journal.today ? journal.days.clockMinutes(of: journal.clock()) : nil)
                .padding(.horizontal, Space.l).padding(.vertical, Space.s).card(.pane).padding(.top, Space.s)
            VStack(spacing: Space.xs) {
                // The last had on top, and those with no time after.
                ForEach(food.meals.reversed().filter { $0.time != nil } + food.meals.filter { $0.time == nil }, id: \.atMs) { meal in
                    MealRow(meal: meal, id: ids[meal.atMs], most: most(food))
                }
            }
            .padding(.top, Space.m)
            AddButton("Add a meal") { navigator.start(.meal(day: day)) }
            others(food)
        }
        .task(id: Read(day: held ? nil : day, revision: journal.wholeRevision)) {
            guard !held else { return }
            older = await journal.allRecords(.meals).compactMap { r in r.opened.flatMap { Meal.read(.object($0)) }.map { (r.id, $0) } }.filter { !$0.1.settled }
            olderFigures = await FoodPast.read(journal, days: Self.days)
        }
        .popup(isPresented: $picking) {
            DayPicker(day: day, meals: first) { picked in
                picking = false
                day = picked
            }
            .frame(height: 480)
            .padding(.horizontal, -Space.gutter)
        }
    }

    private struct Read: Hashable {
        let day: DayKey?
        let revision: Int
    }

    /// The day's largest meal, by protein, which every meal's bar is drawn against.
    private func most(_ food: FoodDay) -> Double {
        ProteinDay(food: food, aim: journal.mealGuide.aim).perMeal.compactMap { $0 }.max() ?? 0
    }

    /// Every other figure someone gave, group by group, and under each the names of those nobody did.
    @ViewBuilder private func others(_ food: FoodDay) -> some View {
        if !food.meals.isEmpty {
            ForEach(NutrientNames.Group.allCases, id: \.self) { group in
                let all = NutrientNames.order.filter { NutrientNames.group($0) == group && ![.kcal, .proteinG, .caffeineMg].contains($0) }
                let known = all.filter { food.totals[$0] != nil }
                // No label has to give these, so their absence says nothing.
                let not = group == .more ? [] : all.filter { food.totals[$0] == nil }
                if !known.isEmpty || !not.isEmpty {
                    let goals = journal.nutrientGoals(known)
                    CardGroup(group.rawValue) {
                        VStack(alignment: .leading, spacing: Space.m) {
                            ForEach(known, id: \.self) { n in
                                Button { navigator.open(.foodTrends(n.rawValue)) } label: { NutrientLine(food: food, nutrient: n, goal: goals[n]) }
                                    .buttonStyle(SkinPress(.linkRow))
                            }
                            if !not.isEmpty {
                                Text("Not known: \(not.map { NutrientNames.name($0).lowercasedFirst }.joined(separator: ", "))")
                                    .type(TypeScale.bodyS, .muted).frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                }
            }
        }
    }
}

/// One meal: when, what, its energy, and its protein as a bar.
private struct MealRow: View {
    let meal: Meal
    let id: String?
    let most: Double
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        let items = meal.items.map(MealItemInput.init)
        let given = meal.items.compactMap { $0.nutrients.values[.proteinG] }
        // Nobody has said so: only what the habit goes with.
        let usual = !meal.items.isEmpty && meal.items.allSatisfy(\.guess)
        Button { if let id { navigator.start(.mealEdit(id: id)) } } label: {
            VStack(alignment: .leading, spacing: Space.xs) {
                AdaptiveRow(spacing: Space.s) {
                    if let time = meal.time { Text(time).type(TypeScale.monoM, .muted) }
                    Text(meal.text).type(TypeScale.rowTitle).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    if id != nil { Chevron() }
                }
                Text(MealWords.figures(items, journal: journal) + (usual ? " · your usual" : "")).type(TypeScale.bodyS, .muted)
                CountMarks(counted(items))
                if given.reduce(0, +) >= 0.5 { ShareBar(share: given.reduce(0, +) / max(most, 1)) }
            }
            .padding(Space.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(.tile)
        }
        .buttonStyle(SkinPress(.card))
        .disabled(id == nil)
        .accessibilityElement(children: .combine)
    }

    /// Each habit once, with all of it the meal counts as.
    private func counted(_ items: [MealItemInput]) -> [CoachState.HabitAmount] {
        items.flatMap { $0.counts ?? [] }.reduce(into: []) { out, c in
            if let i = out.firstIndex(where: { $0.habit == c.habitId }) { out[i].amount += c.quantity } else { out.append(.init(habit: c.habitId, amount: c.quantity)) }
        }
    }
}

/// One nutrient of the day: its figure, and a bar to its goal where it has one.
private struct NutrientLine: View {
    let food: FoodDay
    let nutrient: Nutrient
    let goal: NutrientGoal?

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            AdaptiveRow(spacing: Space.xs) {
                Text(NutrientNames.name(nutrient)).type(TypeScale.body)
                Spacer(minLength: 0)
                Text(amount).type(TypeScale.monoM)
            }
            if let goal, let value = food.totals[nutrient] { GoalBar(value: value, goal: goal, small: true) }
            if let known = food.knownWords(nutrient) { Text(known).type(TypeScale.bodyS, .muted) }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    /// "52 g"; "~" marks an estimate.
    private var amount: String {
        guard let v = food.totals[nutrient] else { return "" }
        let figure = v >= 10 ? String(Int(v.rounded())) : String(format: "%.1f", v)
        return "\(food.estimated.contains(nutrient) ? "~" : "")\(figure) \(NutrientNames.unit(nutrient))"
    }
}

extension FoodDay {
    /// "82% known" where only some of the day's food, by its energy, gave the figure.
    func knownWords(_ n: Nutrient) -> String? {
        // A supplement's share of the day's energy says nothing of how much was taken.
        guard totals[n] != nil, n != .creatineG, let share = known[n], share < 1 else { return nil }
        return "\(max(1, min(99, Int((share * 100).rounded()))))% known"
    }
}

extension String {
    var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() }
}

enum NutrientNames {
    enum Group: String, CaseIterable { case label = "On the label", vitamin = "Vitamins", mineral = "Minerals", more = "Also" }

    static func group(_ n: Nutrient) -> Group {
        switch n {
        case .kcal, .proteinG, .carbG, .sugarG, .fatG, .satFatG, .fibreG, .saltG: .label
        case .monoFatG, .polyFatG, .transFatG, .omega3G, .alcoholG, .cholesterolMg, .caffeineMg, .creatineG: .more
        case .vitAUg, .vitCMg, .vitDUg, .vitEMg, .vitKUg, .b1Mg, .b2Mg, .b3Mg, .b5Mg, .b6Mg, .b7Ug, .folateUg, .b12Ug, .cholineMg: .vitamin
        default: .mineral
        }
    }

    /// The order the Day lists them in.
    static let order: [Nutrient] = Nutrient.allCases

    static func unit(_ n: Nutrient) -> String {
        let raw = n.rawValue
        if n == .kcal { return "kcal" }
        if raw.hasSuffix("Mg") { return "mg" }
        if raw.hasSuffix("Ug") { return "µg" }
        return "g"
    }

    static func name(_ n: Nutrient) -> String {
        switch n {
        case .kcal: "Energy"
        case .proteinG: "Protein"
        case .carbG: "Carbs"
        case .sugarG: "Sugars"
        case .fatG: "Fat"
        case .satFatG: "Saturated fat"
        case .monoFatG: "Monounsaturated fat"
        case .polyFatG: "Polyunsaturated fat"
        case .transFatG: "Trans fat"
        case .omega3G: "Omega-3"
        case .fibreG: "Fibre"
        case .saltG: "Salt"
        case .alcoholG: "Alcohol"
        case .cholesterolMg: "Cholesterol"
        case .caffeineMg: "Caffeine"
        case .vitAUg: "Vitamin A"
        case .vitCMg: "Vitamin C"
        case .vitDUg: "Vitamin D"
        case .vitEMg: "Vitamin E"
        case .vitKUg: "Vitamin K"
        case .b1Mg: "Thiamin (B1)"
        case .b2Mg: "Riboflavin (B2)"
        case .b3Mg: "Niacin (B3)"
        case .b5Mg: "Pantothenic acid (B5)"
        case .b6Mg: "Vitamin B6"
        case .b7Ug: "Biotin (B7)"
        case .folateUg: "Folate"
        case .b12Ug: "Vitamin B12"
        case .calciumMg: "Calcium"
        case .ironMg: "Iron"
        case .magnesiumMg: "Magnesium"
        case .phosphorusMg: "Phosphorus"
        case .potassiumMg: "Potassium"
        case .zincMg: "Zinc"
        case .copperMg: "Copper"
        case .manganeseMg: "Manganese"
        case .seleniumUg: "Selenium"
        case .iodineUg: "Iodine"
        case .chlorideMg: "Chloride"
        case .cholineMg: "Choline"
        case .creatineG: "Creatine"
        }
    }
}

/// What the goals are worked out from, a question a page with the answer it has: the goals, sex, height, a baby and how it is
/// fed, the menopause, meals a day and the way of eating.
struct FoodAnswersFlow: View {
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @State private var asking = I.look

    private typealias I = FoodAnswers.Intake
    private static let ids = [I.look, I.sex, I.pregnancy, I.feeding, I.babyMonths, I.dairyFree, I.menopause, I.height, I.meals, I.way]

    private func pages() -> [IntakeItem] {
        let answers = answers, age = journal.trainingProfile.map { journal.today.year - Int($0.birthYear) }
        return Self.ids.compactMap { id in IntakeItem.all.first { $0.id == id } }.filter { $0.applies(answers, age: age) }
    }

    private var answers: [String: CoachState.IntakeAnswer] {
        Dictionary(journal.appState.intake.answers.map { ($0.id, $0.answer) }, uniquingKeysWith: { a, _ in a })
    }

    var body: some View {
        let all = pages(), page = all.firstIndex { $0.id == asking } ?? 0
        FlowSteps(asking) { id in
            if let question = IntakeItem.all.first(where: { $0.id == id }) {
                IntakePage(
                    question: question, given: answers[id], page: page, of: all.count,
                    back: { if page > 0 { asking = all[page - 1].id } else { navigator.endFlow() } }, done: next)
            }
        }
    }

    /// The answer just given decides what is asked after it, so the next page waits for it to be kept here.
    private func next() {
        let from = asking
        Task {
            try? await Task.sleep(for: .milliseconds(120))
            let place = Self.ids.firstIndex(of: from) ?? 0, left = Set(Self.ids[(place + 1)...])
            if let after = pages().first(where: { left.contains($0.id) }) { asking = after.id } else { navigator.endFlow() }
        }
    }
}

/// The protein aim in the conversation.
struct AimCard: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        let aim = journal.mealGuide.aim
        VStack(alignment: .leading, spacing: Space.s) {
            Text("Your protein aim: \(aim.rough ? "~" : "")\(aim.low) to \(aim.high) g.").type(TypeScale.rowTitle)
            Button {
                navigator.open(.nutritionGoals)
            } label: {
                ProteinRangeBar(day: ProteinDay(food: journal.foodDay(journal.today), aim: aim)).contentShape(Rectangle())
            }
            .buttonStyle(SkinPress(.linkRow))
            .accessibilityHint("Goals")
        }
    }
}
