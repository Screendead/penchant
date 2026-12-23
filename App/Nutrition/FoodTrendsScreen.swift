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
    /// Meals before the live window, read once.
    @State private var older: [Meal] = []
    @State private var olderEntries: [Entry] = []

    static let ranges = [7, 30, 90]

    init(nutrient: String) { _nutrient = State(initialValue: Nutrient(rawValue: nutrient) ?? .proteinG) }

    var body: some View {
        let all = older + journal.meals.map(\.meal)
        let byDay = Dictionary(grouping: all, by: \.day)
        let entries = Dictionary(grouping: olderEntries + journal.entries) { journal.days.day(containing: $0.createdAt.date) }
        let trend = FoodTrend(nutrient, days: days, today: journal.today) { day in
            journal.withHabits(
                nutrient, food: FoodDay.of(byDay[day.text] ?? [], day: day).totals[nutrient], entries: entries[day] ?? [])
        }
        let goal = journal.mealGuide.goals.first { $0.nutrient == nutrient }
        let unit = GoalWords.unit(nutrient)
        let figures = ChartFigures(trend, name: NutrientNames.name(nutrient), unit: unit)
        let whole = trend.whole.count
        Page("Food", back: { navigator.back() }) {
            NutrientSwitch(choices: choices(all), selected: nutrient) { n in withAnimation(look.change()) { nutrient = n } }
            HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                Text(trend.average.map { journal.number($0 >= 10 ? $0.rounded() : ($0 * 10).rounded() / 10) } ?? "–").type(TypeScale.countXL)
                    .contentTransition(.numericText())
                Text("\(unit) a day").type(TypeScale.bodyL, .muted)
            }
            .accessibilityElement(children: .combine)
            .padding(.top, Space.l)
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
            Segments("Range", Self.ranges.map { .init($0, "\($0) days") }, selected: days) { n in
                withAnimation(look.change()) { days = n }
            }
            .padding(.top, Space.l)
        }
        .task(id: journal.wholeRevision) {
            let live = Set(journal.meals.map(\.id))
            let start = journal.today.adding(days: 1 - (Self.ranges.last ?? 90)), from = start.text
            let held = Set(journal.entries.map(\.id))
            olderEntries = await journal.entries(from: start).filter { !held.contains($0.id) }
            older = await journal.allRecords(.meals).filter { !live.contains($0.id) }
                .compactMap { r in r.opened.flatMap { Meal.read(.object($0)) } }.filter { $0.day >= from }
        }
    }

    /// Those with a goal first, then every other nutrient any meal gave a figure for.
    private func choices(_ meals: [Meal]) -> [Nutrient] {
        let first = journal.mealGuide.goals.map(\.nutrient)
        let given = Set(meals.flatMap(\.items).flatMap(\.nutrients.values.keys))
        let units = Set(journal.activeHabits.compactMap(\.strength?.unit))
        return first + NutrientNames.order.filter { n in
            !first.contains(n) && (given.contains(n) || (n == .caffeineMg && units.contains(.mg)) || (n == .alcoholG && units.contains(.ukUnit)))
        }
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
                HStack(spacing: Space.l) {
                    ForEach(choices, id: \.self) { n in
                        Button { choose(n) } label: {
                            Text(NutrientNames.name(n)).type(TypeScale.displayM, n == selected ? .text : .muted)
                                .frame(minHeight: Sizes.hitTarget)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(n == selected ? .isSelected : [])
                        .id(n)
                    }
                }
            }
            .scrollClipDisabled()
            .onAppear { reader.scrollTo(selected, anchor: .center) }
        }
    }
}
