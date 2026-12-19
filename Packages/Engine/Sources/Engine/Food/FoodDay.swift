import Foundation
import Store

/// One day's food figures. The only sum of meals: Today's protein line, the Day, the coach's totals and Trends all
/// read it.
public struct FoodDay: Equatable, Sendable {
    public var day: DayKey
    /// The day's meals by time, an untimed one last, then by when it was logged.
    public var meals: [Meal]
    /// Each nutrient someone gave a figure for; one nobody gave is absent, never 0.
    public var totals: [Nutrient: Double] = [:]
    /// Nutrients whose total holds an estimate.
    public var estimated: Set<Nutrient> = []
    /// For each nutrient in `totals`, the share of the day's energy (0 to 1, two places) whose food gave it. An item
    /// with no kcal weighs as the mean of those with one, and all weigh alike when none has any.
    public var known: [Nutrient: Double] = [:]

    public init(day: DayKey, meals: [Meal]) {
        self.day = day
        self.meals = meals
    }

    /// The frozen app's `dayTotals` over `NutrientTotals.of`: summed as kept, rounded once to five significant
    /// figures.
    public static func of(_ meals: [Meal], day: DayKey) -> FoodDay {
        let mine = meals.filter { $0.day == day.text }.sorted {
            let a = $0.time ?? "~", b = $1.time ?? "~"
            return a != b ? a < b : $0.atMs < $1.atMs
        }
        var out = FoodDay(day: day, meals: mine)
        let items = mine.flatMap(\.items)
        let given = items.compactMap { $0.nutrients.values[.kcal] }
        let mean = given.isEmpty ? 0 : given.reduce(0, +) / Double(given.count)
        let weights = items.map { mean == 0 ? 1 : $0.nutrients.values[.kcal] ?? mean }
        let weight = weights.reduce(0, +)
        for n in Nutrient.allCases {
            var total = 0.0, share = 0.0, any = false, est = false
            for (i, item) in items.enumerated() {
                guard let v = item.nutrients.values[n] else { continue }
                any = true
                total += v
                share += weights[i]
                if item.est { est = true }
            }
            guard any else { continue }
            out.totals[n] = figure(total)
            out.known[n] = (share / weight * 100).rounded() / 100
            if est { out.estimated.insert(n) }
        }
        return out
    }

    /// Dart's `double.parse(v.toStringAsPrecision(5))`.
    static func figure(_ v: Double) -> Double { Double(String(format: "%.5g", v)) ?? v }
}
