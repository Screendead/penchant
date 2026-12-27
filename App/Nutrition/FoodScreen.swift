import Actions
import Engine
import Kit
import Store
import SwiftUI

/// The answers flow's one write: each answer through `intake.answer` into `appState`, under the frozen app's ids; a
/// choice question's answer as `choices`, "None of these" as skipped, height as `number`.
enum FoodAnswersSaving {
    static let none = "None of these"

    @MainActor static func save(choices: [String: String], heightCm: Double?, journal: JournalModel) async {
        for (id, choice) in choices.sorted(by: { $0.key < $1.key }) {
            let input =
                choice == none ? IntakeAnswerSave.Input(id: id, skipped: true) : IntakeAnswerSave.Input(id: id, choices: [choice])
            _ = try? await journal.runner.run(IntakeAnswerSave.self, input, ctx: journal.context(via: .sheet), confirmed: true)
        }
        if let heightCm {
            _ = try? await journal.runner.run(
                IntakeAnswerSave.self, .init(id: FoodAnswers.Intake.height, number: heightCm),
                ctx: journal.context(via: .sheet), confirmed: true)
        }
    }
}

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
        if sessionLogs.contains(where: { $0.plannedFor == today.text && $0.served?.spec.kind == .strength }) { return true }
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
        for log in sessionLogs where log.plannedFor == day.text && log.outcome != .skipped {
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
    let day: DayKey
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        let food = journal.foodDay(day)
        let today = day == journal.today
        let ids = Dictionary(journal.meals.filter { $0.meal.day == day.text }.map { ($0.meal.atMs, $0.id) }, uniquingKeysWith: { a, _ in a })
        Page("Food", back: { navigator.back() }) {
            Text(today ? "Today" : journal.dayWords(day)).type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            Button { navigator.open(.nutritionGoals) } label: {
                FoodToday(food: food, guide: journal.mealGuide, day: day).padding(Space.l).frame(maxWidth: .infinity, alignment: .leading).card(.pane)
            }
            .buttonStyle(SkinPress(.card))
            .accessibilityHint("Goals")
            .padding(.top, Space.m)
            FoodDayStrip(meals: food.meals, now: today ? journal.days.clockMinutes(of: journal.clock()) : nil)
                .padding(.horizontal, Space.l).padding(.vertical, Space.s).card(.pane).padding(.top, Space.s)
            VStack(spacing: Space.xs) {
                ForEach(food.meals, id: \.atMs) { meal in MealRow(meal: meal, id: ids[meal.atMs], most: most(food)) }
            }
            .padding(.top, Space.m)
            AddButton("Add a meal") { navigator.start(.meal(day: day)) }
            others(food)
        }
    }

    /// The day's largest meal, by protein, which every meal's bar is drawn against.
    private func most(_ food: FoodDay) -> Double {
        ProteinDay(food: food, aim: journal.mealGuide.aim).perMeal.compactMap { $0 }.max() ?? 0
    }

    @ViewBuilder private func others(_ food: FoodDay) -> some View {
        let shown = NutrientNames.order.filter { ![.kcal, .proteinG, .caffeineMg].contains($0) && food.totals[$0] != nil }
        if !shown.isEmpty {
            let goals = journal.nutrientGoals(shown)
            VStack(spacing: Space.m) {
                ForEach(shown, id: \.self) { n in
                    Button { navigator.open(.foodTrends(n.rawValue)) } label: { NutrientLine(food: food, nutrient: n, goal: goals[n]) }
                        .buttonStyle(SkinPress(.linkRow))
                }
            }
            .padding(Space.m)
            .card(.pane)
            .padding(.top, Space.xl)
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
        Button { if let id { navigator.start(.mealEdit(id: id)) } } label: {
            VStack(alignment: .leading, spacing: Space.xs) {
                AdaptiveRow(spacing: Space.s) {
                    if let time = meal.time { Text(time).type(TypeScale.monoM, .muted) }
                    Text(meal.text).type(TypeScale.rowTitle).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    if id != nil { Chevron() }
                }
                Text([journal.countWords(items), MealWords.figures(items, journal: journal)].compactMap { $0 }.joined(separator: " · "))
                    .type(TypeScale.bodyS, .muted)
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
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    /// "52 g"; "~" marks an estimate, and "+" a figure only some of the day's food gave.
    private var amount: String {
        guard let v = food.totals[nutrient] else { return "" }
        let figure = v >= 10 ? String(Int(v.rounded())) : String(format: "%.1f", v)
        let part = (food.known[nutrient] ?? 1) < 1 ? "+" : ""
        return "\(food.estimated.contains(nutrient) ? "~" : "")\(figure)\(part) \(NutrientNames.unit(nutrient))"
    }
}

enum NutrientNames {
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

/// Six questions under the frozen app's intake ids: goal, sex, pregnancy, feeding, height, way of eating.
struct FoodAnswersFlow: View {
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @State private var page = 0
    @State private var answers: [String: String] = [:]
    @State private var height = ""

    private typealias I = FoodAnswers.Intake

    private var pages: [(id: String, title: String, choices: [String])] {
        var out: [(String, String, [String])] = [
            (I.look, "What do you want from your food?", [I.loseFat, I.buildMuscle, I.stronger, FoodAnswersSaving.none]),
            (I.sex, "Your sex", [I.male, "Female", "Neither of these fits me"]),
        ]
        if choice(I.sex) != I.male {
            out.append((I.pregnancy, "Pregnant, or a baby this year?",
                        ["No", I.pregnantFirst, I.pregnantSecond, I.pregnantThird, I.hadBaby]))
        }
        if choice(I.pregnancy) == I.hadBaby {
            out.append((I.feeding, "Feeding your baby breast milk?", [I.feedingOnly, I.feedingPartly, I.feedingNo]))
        }
        out.append((I.height, "How tall are you?", []))
        out.append((I.way, "Do you eat a particular way?",
                    ["Anything", "Vegetarian", "Vegan", "Pescatarian", "Halal", "Kosher", "Low-carb", "Something else"]))
        return out
    }

    var body: some View {
        let all = pages
        let p = all[min(page, all.count - 1)]
        FlowPage(
            p.title, page: page, of: all.count, back: page > 0 ? { page -= 1 } : nil,
            leave: FlowAction("Close") { navigator.endFlow() },
            primary: p.choices.isEmpty
                ? FlowAction("Next", enabled: Double(height).map { (120...230).contains($0) } ?? false) {
                    advance(all.count)
                } : nil
        ) {
            if p.choices.isEmpty {
                KitField("Centimetres", text: $height).startsTyping().keyboardType(.decimalPad)
            } else {
                VStack(spacing: ChoiceRow.gap) {
                    ForEach(p.choices, id: \.self) { c in
                        ChoiceRow(c) {
                            answers[p.id] = c
                            advance(all.count)
                        }
                    }
                }
            }
        }
    }

    private func choice(_ id: String) -> String? { answers[id] }

    private func advance(_ count: Int) {
        if page + 1 < count {
            page += 1
        } else {
            // An answer whose question a later answer took away, such as pregnancy after "Male", is not saved.
            let asked = Set(pages.map(\.id))
            let given = answers.filter { asked.contains($0.key) }
            let cm = Double(height)
            // Offline each answer waits for its write to be kept, so the flow does not wait with them.
            Task { await FoodAnswersSaving.save(choices: given, heightCm: cm, journal: journal) }
            navigator.endFlow()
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
