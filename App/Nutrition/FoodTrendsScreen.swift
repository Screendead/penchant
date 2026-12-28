import Engine
import Kit
import Store
import SwiftUI

/// Food › Trends: one nutrient a day on History's chart, its goal a band behind the bars, the range under it.
struct FoodTrendsScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look
    @State private var nutrient: Nutrient
    @State private var days = 30
    @State private var held: FoodPast?

    static let ranges = [7, 30, 90]

    init(nutrient: String) { _nutrient = State(initialValue: Nutrient(rawValue: nutrient) ?? .proteinG) }

    var body: some View {
        let trend = FoodTrend(nutrient, days: days, today: journal.today, part: { held?.part[$0]?.contains(nutrient) == true }) { held?.figures[$0]?[nutrient] }
        let goal = journal.nutrientGoal(nutrient)
        let unit = GoalWords.unit(nutrient)
        let figures = ChartFigures(trend, name: NutrientNames.name(nutrient), unit: unit)
        let whole = trend.whole.count
        Page("Food", back: { navigator.back() }) {
            Text("Food trends").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            NutrientSwitch(choices: choices, selected: nutrient) { n in withAnimation(look.change()) { nutrient = n } }
                .padding(.top, Space.m)
            Pane {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                        Text(trend.average.map { journal.number($0 >= 10 ? $0.rounded() : ($0 * 10).rounded() / 10) } ?? "–").type(TypeScale.countXL)
                            .contentTransition(.numericText())
                        Text("\(unit) a day").type(TypeScale.bodyL, .muted)
                    }
                    .accessibilityElement(children: .combine)
                    if let basis = basis(trend) { Text(basis).type(TypeScale.body, .muted).padding(.top, Space.xxs) }
                    if let goal, whole > 0 {
                        Text("\(GoalWords.aim(goal, journal: journal).capitalizedFirst) on \(trend.met(goal)) of \(whole) days.")
                            .type(TypeScale.bodyL).padding(.top, Space.xs)
                    }
                    TrendsChart(
                        figures: figures, spec: ChartSpec(series: [ChartSpec.Series(.habit)], rangeDays: days),
                        band: goal.map { ($0.low ?? 0)...($0.high ?? .infinity) },
                        readout: { i in
                            guard trend.starts.indices.contains(i) else { return nil }
                            let day = trend.starts[i]
                            return BucketReadout(
                                when: day == journal.today ? "Today" : journal.dayWords(day),
                                amount: trend.values[i].map { "\(journal.number($0.rounded())) \(unit)" } ?? "No figure", day: day, late: nil)
                        },
                        open: { navigator.open(.foodDay($0)) }
                    )
                    .padding(.top, Space.m)
                }
            }
            .padding(.top, Space.m)
            Segments("Range", Self.ranges.map { .init($0, "\($0) days") }, selected: days) { n in
                withAnimation(look.change()) { days = n }
            }
            .padding(.top, Space.l)
        }
        .task(id: Key(whole: journal.wholeRevision, meals: journal.meals.count, entries: journal.entries.count, today: journal.today)) {
            held = await FoodPast.read(journal, days: Self.ranges.last ?? 90)
        }
    }

    /// What the average rests on: "Over 12 of the 14 days with a meal logged. Paler bars are part known."
    private func basis(_ trend: FoodTrend) -> String? {
        guard let held else { return nil }
        let logged = trend.starts.filter { held.logged.contains($0) }.count, known = trend.values.compactMap(\.self).count
        guard logged > 0 else { return "No meals logged in these days." }
        let days = "\(logged) day\(logged == 1 ? "" : "s") with a meal logged"
        let pale = trend.part.contains(true) ? " Paler bars are part known." : ""
        return (known == 0 ? "None of the \(days) gives this." : known >= logged ? "Over \(days)." : "Over \(known) of the \(days).") + pale
    }

    private struct Key: Hashable {
        let whole: Int
        let meals: Int
        let entries: Int
        let today: DayKey
    }

    /// Those with a goal first, then every other nutrient any meal gave a figure for.
    private var choices: [Nutrient] {
        let first = journal.mealGuide.goals.map(\.nutrient)
        let given = Set((held?.figures.values).map { $0.flatMap(\.keys) } ?? [])
        return first + NutrientNames.order.filter { !first.contains($0) && ($0 == nutrient || given.contains($0)) }
    }
}

/// Each day's figure for every nutrient, habits' caffeine and alcohol with them, worked out once per read of the
/// journal and off the main thread.
struct FoodPast: Sendable {
    let figures: [DayKey: [Nutrient: Double]]
    /// The days with a meal, and what only some of a day's food gave.
    var logged: Set<DayKey> = []
    var part: [DayKey: Set<Nutrient>] = [:]

    @MainActor static func read(_ journal: JournalModel, days: Int) async -> FoodPast {
        let start = journal.today.adding(days: 1 - days), model = journal.days, today = journal.today
        let records = await journal.allRecords(.meals), entries = await journal.entries(from: start)
        let strengths = Dictionary(
            journal.habits.compactMap { h in h.strength.map { (h.id, FigureStrength($0)) } }, uniquingKeysWith: { a, _ in a })
        return await Task.detached(priority: .userInitiated) {
            let meals = records.compactMap { r in r.opened.flatMap { Meal.read(.object($0)) } }.filter { $0.day >= start.text && !$0.settled }
            let byDay = Dictionary(grouping: meals, by: \.day)
            var out: [DayKey: [Nutrient: Double]] = [:], logged: Set<DayKey> = [], part: [DayKey: Set<Nutrient>] = [:]
            var day = start
            while day <= today {
                if let mine = byDay[day.text] {
                    let food = FoodDay.of(mine, day: day)
                    logged.insert(day)
                    part[day] = Set(food.known.filter { $0.value < 1 && $0.key != .creatineG }.keys)
                    var totals = food.totals
                    totals[.alcoholG] = totals[.alcoholG].map { $0 / FigureStrength.gramsPerUkUnit }
                    out[day] = totals
                }
                day = day.adding(days: 1)
            }
            // A drink logged as food has its figure there already.
            var asFood: [Nutrient: Set<String>] = [:]
            for item in meals.flatMap(\.items) {
                for n in [Nutrient.caffeineMg, .alcoholG] where item.nutrients.values[n] != nil {
                    asFood[n, default: []].formUnion((item.counts ?? []).map(\.entry))
                }
            }
            for entry in entries {
                guard let strength = strengths[entry.viceID], let amount = strength.of(HabitUse(entry: entry)) else { continue }
                let n: Nutrient? = strength.unit == .mg ? .caffeineMg : strength.unit == .ukUnit ? .alcoholG : nil
                if let n, asFood[n]?.contains(entry.id) != true { out[model.day(containing: entry.createdAt.date), default: [:]][n, default: 0] += amount }
            }
            return FoodPast(figures: out, logged: logged, part: part)
        }.value
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

/// The nutrient on show, in one row that scrolls sideways, as History's habits do.
private struct NutrientSwitch: View {
    let choices: [Nutrient]
    let selected: Nutrient
    let choose: (Nutrient) -> Void

    var body: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Space.xs) {
                    ForEach(choices, id: \.self) { n in
                        ChoiceChip(NutrientNames.name(n), on: n == selected) { choose(n) }.id(n)
                    }
                }
            }
            .scrollClipDisabled()
            .onAppear { reader.scrollTo(selected, anchor: .center) }
        }
    }
}
