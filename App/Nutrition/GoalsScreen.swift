import Engine
import Kit
import Store
import SwiftUI

/// Food › Goals: today against each goal, a bar a nutrient with its range marked. A bar opens that nutrient's trend.
struct NutritionGoalsScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    /// Drawn without a range, and only on a day that has a figure.
    private static let bare: [Nutrient] = [.sugarG, .caffeineMg, .alcoholG]
    private static let order: [Nutrient] = [.proteinG, .kcal, .fatG, .fibreG, .sugarG, .saltG, .caffeineMg, .alcoholG]

    var body: some View {
        let today = journal.today
        let food = journal.foodDay(today)
        let answers = journal.foodAnswers
        let guide = journal.mealGuide
        Page("Food", back: { navigator.back() }) {
            QuietButton("About you", ink: .text) { navigator.start(.foodAnswers) }
                .lineLimit(1).fixedSize().dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        } content: {
            Text("Goals").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            VStack(spacing: Space.xs) {
                ForEach(Self.order, id: \.self) { n in
                    let goal = guide.goals.first { $0.nutrient == n }
                    let value = value(n, food: food, today: today)
                    if goal != nil || (Self.bare.contains(n) && value != nil) {
                        Button { navigator.open(.foodTrends(n.rawValue)) } label: {
                            GoalRow(
                                nutrient: n, value: value, estimated: food.estimated.contains(n), unknown: !food.meals.isEmpty,
                                // The day's caffeine and alcohol are its habits' too, which its meals' share says nothing of.
                                known: n == .caffeineMg || n == .alcoholG ? nil : food.knownWords(n), goal: goal
                            ) {
                                if n == .proteinG, let meals = answers.mealsADay, meals > 1 {
                                    MealSplit(day: ProteinDay(food: food, aim: guide.aim), meals: meals).padding(.top, Space.xs)
                                }
                            }
                        }
                        .buttonStyle(SkinPress(.card))
                    }
                }
            }
            .padding(.top, Space.m)
            RowCard { LinkRow(MealGuideScreen.title(guide.aim)) { navigator.open(.mealGuide) } }.padding(.top, Space.m)
            if guide.aim.rough {
                QuietButton("Add your weight", ink: .text) { navigator.start(.weight) }.padding(.top, Space.s)
            }
        }
    }

    private func value(_ n: Nutrient, food: FoodDay, today: DayKey) -> Double? {
        switch n {
        case .caffeineMg: journal.caffeineMg(on: today)
        case .alcoholG: journal.alcoholUnits(on: today)
        default: food.totals[n]
        }
    }
}

enum GoalWords {
    /// "135–155", "30", "2,200": the range without its unit; "~" when it is worked out rather than given.
    @MainActor static func range(_ goal: NutrientGoal, journal: JournalModel) -> String {
        let ends = [goal.low, goal.high].compactMap { $0 }.map(journal.number)
        return (goal.rough ? "~" : "") + (ends.count == 2 && ends[0] == ends[1] ? ends[0] : ends.joined(separator: "–"))
    }

    /// After a figure: "of 135–155 g", "g, at least 30", "g, at most 6"; its unit alone with no goal.
    @MainActor static func after(_ n: Nutrient, _ goal: NutrientGoal?, journal: JournalModel) -> String {
        guard let goal else { return unit(n) }
        if goal.low != nil, goal.high != nil { return "of \(range(goal, journal: journal)) \(unit(n))" }
        return "\(unit(n)), at \(goal.low == nil ? "most" : "least") \(range(goal, journal: journal))"
    }

    /// "135–155 g", "at least 30 g", "at most 6 g".
    @MainActor static func aim(_ goal: NutrientGoal, journal: JournalModel) -> String {
        let words = "\(range(goal, journal: journal)) \(NutrientNames.unit(goal.nutrient))"
        if goal.low == nil { return "at most \(words)" }
        return goal.high == nil ? "at least \(words)" : words
    }

    static func unit(_ n: Nutrient) -> String { n == .alcoholG ? "units" : NutrientNames.unit(n) }
}

/// One nutrient today: its name, figure and goal over a bar.
struct GoalRow<Under: View>: View {
    let nutrient: Nutrient
    let value: Double?
    let estimated: Bool
    /// Meals were logged and none gave this figure.
    let unknown: Bool
    /// "82% known", where some of the day's food gave no figure.
    let known: String?
    let goal: NutrientGoal?
    @ViewBuilder let under: Under
    @Environment(JournalModel.self) private var journal

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            AdaptiveRow(spacing: Space.xs) {
                Text(NutrientNames.name(nutrient)).type(TypeScale.rowTitle)
                Spacer(minLength: 0)
                HStack(alignment: .firstTextBaseline, spacing: Space.xxs) {
                    Text(figure).type(TypeScale.monoL).fontWeight(.bold)
                    Text(GoalWords.after(nutrient, goal, journal: journal)).type(TypeScale.bodyS, .muted)
                }
            }
            if let goal { GoalBar(value: value ?? 0, goal: goal) }
            if let known { Text(known).type(TypeScale.bodyS, .muted) }
            under
        }
        .padding(.horizontal, Space.m)
        .padding(.vertical, Space.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(.tile)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            ["\(NutrientNames.name(nutrient)), \(figure) \(GoalWords.after(nutrient, goal, journal: journal))", known]
                .compactMap(\.self).joined(separator: ", "))
        .accessibilityAddTraits(.isButton)
    }

    private var figure: String {
        guard let value else { return unknown ? "–" : "0" }
        return (estimated ? "~" : "") + journal.number(value >= 10 ? value.rounded() : (value * 10).rounded() / 10)
    }
}

/// A figure from nothing to past its goal, the goal's range outlined on it: a window between two ends, open to the
/// right for an amount to reach and to the left for a most.
struct GoalBar: View {
    let value: Double
    let goal: NutrientGoal
    /// In a list of many: a thinner bar.
    var small = false
    @Environment(\.look) private var look

    private var track: CGFloat { small ? Space.xs - 2 : Space.s }
    private var window: CGFloat { small ? Space.s : Space.l + 2 }

    var body: some View {
        let top = max((goal.high ?? goal.low ?? 1) * 1.2, value * 1.04, .ulpOfOne)
        let low = goal.low ?? 0, high = goal.high ?? top
        let over = goal.standing(value) == .over
        let ink = over ? look.palette.danger.color : look.palette.text.color
        if let own = look.skin.meter(SkinMeter(share: value / top, window: (low / top)...(high / top), ink: ink), look: look) {
            own.accessibilityHidden(true)
        } else {
            plain(top: top, low: low, high: high, ink: ink)
        }
    }

    private func plain(top: Double, low: Double, high: Double, ink: Color) -> some View {
        GeometryReader { bar in
            let x: (Double) -> CGFloat = { bar.size.width * CGFloat(min(max($0 / top, 0), 1)) }
            let span = max(x(high) - x(low), Space.xs)
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: look.corner(track / 2)).fill(look.palette.line.color).frame(height: track)
                RoundedRectangle(cornerRadius: look.corner(track / 2))
                    .fill(ink)
                    .frame(width: value > 0 ? max(x(value), track) : 0, height: track)
                RoundedRectangle(cornerRadius: look.corner(small ? Space.xxs : Space.xs))
                    .strokeBorder(look.palette.outline.color, lineWidth: 1.5)
                    .frame(width: span, height: window)
                    .offset(x: min(x(low), bar.size.width - span))
            }
            .frame(height: window)
        }
        .frame(height: window)
        .changes(on: value)
        .accessibilityHidden(true)
    }
}
