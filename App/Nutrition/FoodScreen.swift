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

    var mealGuide: MealGuide { MealGuide.of(foodAnswers, strengthDay: strengthToday) }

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
        for (id, meal) in meals where meal.day == day.text {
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
            let minutes = log.heart?.minutes ?? 30
            out.append(RimMark(
                id: "session-\(log.id)", minute: minute, minutes: minutes, done: log.outcome == .done,
                label: "Session at \(timeWords(start)), \(minutes) minutes, \(log.outcome == .done ? "done" : "partly done")"))
        }
        return out
    }

    private static func minute(_ hhmm: String) -> Int? {
        let p = hhmm.split(separator: ":").compactMap { Int($0) }
        guard p.count == 2, (0..<24).contains(p[0]), (0..<60).contains(p[1]) else { return nil }
        return p[0] * 60 + p[1]
    }
}

/// The Food place: today's protein as a ring and its meals on the day's line, then tonight's dinner and "I had this"
/// when one is planned and not yet had, else Log a meal; the rest of Food as rows under them.
struct FoodScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @State private var line: String?

    var body: some View {
        let today = journal.today
        let tonight = journal.foodShelves == nil ? nil : journal.tonight
        let dinner = tonight.flatMap { $0.eaten ? nil : $0 }
        FoodPlaceContent(
            food: journal.foodDay(today), aim: journal.mealGuide.aim, savedFoods: journal.coachState.foods.count,
            now: nowMinute, dinnerAt: dinner == nil ? nil : journal.dinnerTime,
            logMeal: { navigator.start(.meal(day: today)) },
            openDay: { navigator.open(.foodDay(today)) },
            openFoods: { navigator.open(.foods) },
            openGoals: { navigator.open(.nutritionGoals) },
            addWeight: { navigator.start(.weight) },
            // Only once the shelves are read: before that the rows would lead to empty pages.
            more: journal.foodShelves == nil ? nil : FoodPlaceRows(tonight: tonight?.meal.name, open: { navigator.open($0) }),
            dinner: dinner.map { t in FoodTonight(name: t.meal.name, had: { had(t) }, line: line) })
    }

    private var nowMinute: Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = journal.timeZone
        let parts = calendar.dateComponents([.hour, .minute], from: journal.clock())
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    private func had(_ tonight: Tonight) {
        Task {
            guard await journal.runPlan(MealPlanHad.self, .init(planID: tonight.planID, mealID: tonight.ref.id))?.outcome == .applied
            else { return }
            line = await TonightRows.kitchenLeft(tonight, journal: journal) ? MealWeekWords.kitchenLeft : nil
        }
    }
}

/// Tonight's planned dinner as Food's action.
struct FoodTonight {
    let name: String
    let had: () -> Void
    var line: String?
}

/// The rows that need the shelves.
struct FoodPlaceRows {
    let tonight: String?
    let open: (Route) -> Void
}

struct FoodPlaceContent: View {
    let food: FoodDay
    let aim: ProteinAim
    let savedFoods: Int
    var now: Int? = nil
    var dinnerAt: Int? = nil
    let logMeal: () -> Void
    let openDay: () -> Void
    let openFoods: () -> Void
    let openGoals: () -> Void
    var addWeight: (() -> Void)? = nil
    var more: FoodPlaceRows? = nil
    var dinner: FoodTonight? = nil
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let day = ProteinDay(food: food, aim: aim)
        VStack(spacing: 0) {
            PlaceHeader("Food")
            ScrollView {
                VStack(alignment: .leading, spacing: Space.xl) {
                    VStack(spacing: Space.s) {
                        Button(action: openGoals) { ProteinRing(day: day) }
                            .buttonStyle(.plain)
                            .accessibilityHint("Goals")
                        if size.isAccessibilitySize {
                            Text("\(day.proteinWords) of \(day.aimWords) protein").type(TypeScale.rowTitle).multilineTextAlignment(.center)
                        }
                        if let energy = day.energyWords { Text(energy).type(TypeScale.body, .muted) }
                        if aim.rough, let addWeight { QuietButton("Add your weight", ink: .text, action: addWeight) }
                    }
                    .frame(maxWidth: .infinity)
                    Button(action: openDay) {
                        FoodDayStrip(meals: food.meals, planned: dinnerAt, now: now)
                            .frame(minHeight: Sizes.hitTarget)
                            .contentShape(Rectangle())
                    }
                        .buttonStyle(.plain)
                        .accessibilityHint("The day")
                    VStack(alignment: .leading, spacing: Space.s) {
                        if let dinner {
                            VStack(alignment: .leading, spacing: Space.xxs) {
                                Text("Tonight").type(TrainType.eyebrow, .muted).textCase(.uppercase)
                                Text(dinner.name).type(TypeScale.displayL).accessibilityAddTraits(.isHeader)
                            }
                            .accessibilityElement(children: .combine)
                            PrimaryButton("I had this", action: dinner.had)
                            if let line = dinner.line { Text(line).type(TypeScale.body, .muted) }
                            QuietButton("Log a meal", ink: .text, action: logMeal).frame(maxWidth: .infinity)
                        } else {
                            PrimaryButton("Log a meal", action: logMeal)
                        }
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        FoodRow("The day", value: mealWords, action: openDay)
                        if let more {
                            FoodRow("Week", value: dinner == nil ? more.tonight.map { "Tonight: \($0)" } : nil) { more.open(.mealWeek) }
                            FoodRow("Shopping") { more.open(.shopping) }
                            FoodRow("Kitchen") { more.open(.kitchen) }
                        }
                        FoodRow("Saved foods", value: savedFoods > 0 ? "\(savedFoods)" : nil, action: openFoods)
                        FoodRow("Goals", value: day.aimWords, action: openGoals)
                        if let more {
                            FoodRow("Weight") { more.open(.weight) }
                            FoodRow("Food settings") { more.open(.foodSettings) }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Space.gutter)
                .padding(.vertical, Space.m)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .ground()
    }

    private var mealWords: String? {
        switch food.meals.count {
        case 0: nil
        case 1: "1 meal"
        case let n: "\(n) meals"
        }
    }
}

/// The day's food: energy and protein against the aim, each meal, then each nutrient someone gave a figure for.
struct FoodDayScreen: View {
    let day: DayKey
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        Page("Food", back: { navigator.back() }) {
            FoodDayContent(
                food: journal.foodDay(day), guide: journal.mealGuide, dayWords: journal.dayWords(day),
                openMeal: { navigator.start(.mealEdit(id: $0)) }, mealIDs: mealIDs,
                openGoals: { navigator.open(.nutritionGoals) })
            if BodyNeeds.whenYouEatBuilt { LinkRow("When you eat") { navigator.open(.whenYouEat) }.padding(.top, Space.l) }
        }
    }

    private var mealIDs: [Int64: String] {
        Dictionary(journal.meals.filter { $0.meal.day == day.text }.map { ($0.meal.atMs, $0.id) }, uniquingKeysWith: { a, _ in a })
    }
}

struct FoodDayContent: View {
    let food: FoodDay
    let guide: MealGuide
    let dayWords: String
    let openMeal: (String) -> Void
    var mealIDs: [Int64: String] = [:]
    let openGoals: () -> Void

    var body: some View {
        let protein = ProteinDay(food: food, aim: guide.aim)
        Text(dayWords).type(TypeScale.displayXL).accessibilityAddTraits(.isHeader).padding(.top, Space.l)
        AdaptiveRow(spacing: Space.xl) {
            figure(protein.proteinWords, "g protein")
            if let kcal = food.totals[.kcal] { figure("\(food.estimated.contains(.kcal) ? "~" : "")\(Int(kcal.rounded()))", "kcal") }
        }
        .padding(.top, Space.xl)
        Button(action: openGoals) { ProteinRangeBar(day: protein).contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .accessibilityHint("Goals")
            .padding(.top, Space.m)
        if !food.meals.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(food.meals, id: \.atMs) { meal in
                    LinkRow(meal.text, lead: meal.time, chevron: mealIDs[meal.atMs] != nil) {
                        if let id = mealIDs[meal.atMs] { openMeal(id) }
                    }
                }
            }
            .padding(.top, Space.xl)
        }
        let shown = NutrientNames.order.filter { food.totals[$0] != nil && $0 != .kcal && $0 != .proteinG }
        if !shown.isEmpty {
            VStack(alignment: .leading, spacing: Space.s) {
                ForEach(shown, id: \.self) { n in
                    AdaptiveRow(spacing: Space.xs) {
                        Text(NutrientNames.name(n)).type(TypeScale.body)
                        Spacer(minLength: 0)
                        Text(amount(n)).type(TypeScale.monoM)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.top, Space.xl)
        }
    }

    private func figure(_ figure: String, _ unit: String) -> some View {
        VStack(alignment: .leading, spacing: Space.xxs) {
            Text(figure).type(TypeScale.countXL)
            Text(unit).type(TypeScale.bodyS, .muted)
        }
        .accessibilityElement(children: .combine)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "52 g"; "~" marks an estimate, and "+" a figure only some of the day's food gave.
    private func amount(_ n: Nutrient) -> String {
        guard let v = food.totals[n] else { return "" }
        let figure = v >= 10 ? String(Int(v.rounded())) : String(format: "%.1f", v)
        let part = (food.known[n] ?? 1) < 1 ? "+" : ""
        return "\(food.estimated.contains(n) ? "~" : "")\(figure)\(part) \(NutrientNames.unit(n))"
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

/// Today against the goals: protein on its range, the split over the day's meals, and energy.
struct NutritionGoalsScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        Page("Food", back: { navigator.back() }) {
            GoalsContent(
                guide: journal.mealGuide, food: journal.foodDay(journal.today), mealsADay: journal.foodAnswers.mealsADay,
                addWeight: { navigator.start(.weight) }, answer: { navigator.start(.foodAnswers) })
        }
    }
}

struct GoalsContent: View {
    let guide: MealGuide
    let food: FoodDay
    let mealsADay: Int?
    var addWeight: (() -> Void)? = nil
    let answer: (() -> Void)?
    @State private var why: Bool

    /// `why` opens the sum behind the aim, for renders.
    init(
        guide: MealGuide, food: FoodDay, mealsADay: Int?, addWeight: (() -> Void)? = nil, answer: (() -> Void)?, why: Bool = false
    ) {
        self.guide = guide
        self.food = food
        self.mealsADay = mealsADay
        self.addWeight = addWeight
        self.answer = answer
        _why = State(initialValue: why)
    }

    var body: some View {
        let day = ProteinDay(food: food, aim: guide.aim)
        Text("Goals").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader).padding(.top, Space.l)
        VStack(alignment: .leading, spacing: Space.xs) {
            eyebrow("Protein today")
            HStack(alignment: .firstTextBaseline, spacing: Space.xxs) {
                Text(day.proteinWords).type(TypeScale.countXL)
                Text("g").type(TypeScale.body, .muted)
            }
            .accessibilityHidden(true)
            ProteinRangeBar(day: day)
            if guide.aim.rough {
                if let addWeight { QuietButton("Add your weight", ink: .text, action: addWeight) }
            } else if let perKg {
                QuietButton("Why \(day.aimWords)?") { why.toggle() }
                if why { Text(perKg).type(TypeScale.body, .muted) }
            }
        }
        .padding(.top, Space.xl)
        .changes(on: why)
        if let mealsADay, mealsADay > 1 {
            VStack(alignment: .leading, spacing: Space.s) {
                AdaptiveRow(spacing: Space.xxs) {
                    eyebrow("Each of \(mealsADay) meals")
                    Spacer(minLength: 0)
                    Text(day.eachWords(over: mealsADay)).type(TypeScale.body)
                }
                MealSplit(day: day, meals: mealsADay)
            }
            .padding(.top, Space.xxl)
        }
        if let energy = food.totals[.kcal] {
            VStack(alignment: .leading, spacing: Space.xs) {
                eyebrow("Energy today")
                HStack(alignment: .firstTextBaseline, spacing: Space.xxs) {
                    Text("\(food.estimated.contains(.kcal) ? "~" : "")\(Int(energy.rounded()))").type(TypeScale.countXL)
                    Text("kcal").type(TypeScale.body, .muted)
                }
                .accessibilityElement(children: .combine)
            }
            .padding(.top, Space.xxl)
        }
        if let answer { LinkRow("About you", action: answer).padding(.top, Space.xxl) }
    }

    private func eyebrow(_ words: String) -> some View {
        Text(words).type(TrainType.eyebrow, .muted).textCase(.uppercase).accessibilityAddTraits(.isHeader)
    }

    /// "1.85–2.15 g per kg for building and keeping muscle × your 72 kg": the sum behind the aim, without the
    /// guide's sentences after it.
    private var perKg: String? { guide.protein.why?.components(separatedBy: ". ").first }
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
                KitField("Centimetres", text: $height).keyboardType(.decimalPad)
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
            .buttonStyle(.plain)
            .accessibilityHint("Goals")
        }
    }
}
