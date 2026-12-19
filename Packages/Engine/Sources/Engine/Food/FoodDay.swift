import Foundation
import Store

/// One day's food figures. The only sum of meals: Today's protein line, the Day, the coach's totals and Trends all
/// read it.
public struct FoodDay: Equatable, Sendable {
    public var day: DayKey
    public var meals: [Meal]
    /// Each nutrient someone gave a figure for; one nobody gave is absent, never 0.
    public var totals: [Nutrient: Double] = [:]
    /// Nutrients whose total holds an estimate.
    public var estimated: Set<Nutrient> = []

    public static func of(_ meals: [Meal], day: DayKey) -> FoodDay {
        FoodDay(day: day, meals: meals.filter { $0.day == day.text })
    }
}
