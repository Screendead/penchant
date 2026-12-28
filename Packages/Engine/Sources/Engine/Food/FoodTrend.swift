import Foundation
import Store

/// One nutrient a day over the last `days` days to today. A day whose food gave no figure is a gap, never a zero.
public struct FoodTrend: Equatable, Sendable {
    public let nutrient: Nutrient
    /// Oldest first, today last.
    public let starts: [DayKey]
    public let values: [Double?]
    /// The days whose figure only some of the food gave.
    public let part: [Bool]

    public init(_ nutrient: Nutrient, days: Int, today: DayKey, part: (DayKey) -> Bool = { _ in false }, value: (DayKey) -> Double?) {
        self.nutrient = nutrient
        starts = (0..<max(days, 1)).map { today.adding(days: $0 + 1 - max(days, 1)) }
        values = starts.map(value)
        self.part = starts.map(part)
    }

    /// The days before today with a figure: today is still being eaten.
    public var whole: [Double] { values.dropLast().compactMap { $0 } }

    /// The mean of the days that count; today's alone when it is the first.
    public var average: Double? {
        let days = whole.isEmpty ? values.compactMap { $0 } : whole
        return days.isEmpty ? nil : days.reduce(0, +) / Double(days.count)
    }

    /// The whole days inside `goal`'s range.
    public func met(_ goal: NutrientGoal) -> Int { whole.filter { goal.standing($0) == .met }.count }
}
