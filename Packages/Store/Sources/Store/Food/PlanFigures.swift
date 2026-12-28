import Foundation

// What a plan's day comes to and what a person ate of it, worked out as the frozen app works it out
// (`MealPlan.totalOf`, `targetOf`, `cookedOf`, and plan_log.dart).

extension MealPlan {
    public func day(_ key: DayKey) -> PlanDay? { days.first { $0.day == key.text } }

    /// The cooked meal `meal` is, or is eaten from; nil for leftovers of a dish no longer on the plan.
    public func cookedOf(_ meal: PlannedMeal) -> PlannedMeal? {
        guard let from = meal.leftover else { return meal }
        return days.first { $0.day == from }?.meals.first { $0.leftover == nil && sameName($0.name) == sameName(meal.name) }
    }

    /// One serving of each of the day's meals, leftovers at their source's figures; a meal only the children eat is left
    /// out.
    public func total(of day: PlanDay) -> MealFigures {
        day.meals.filter { !$0.childOnly }.compactMap { cookedOf($0)?.per }.reduce(.zero, +)
    }

    /// The energy the day was planned to.
    public func target(of day: PlanDay) -> Int64 { day.kcal ?? kcal }
}

extension MealFigures {
    public static let zero = MealFigures(kcal: 0, proteinG: 0, carbG: 0, fatG: 0, fibreG: 0)

    public static func + (a: MealFigures, b: MealFigures) -> MealFigures {
        MealFigures(
            kcal: a.kcal + b.kcal, proteinG: a.proteinG + b.proteinG, carbG: a.carbG + b.carbG, fatG: a.fatG + b.fatG,
            fibreG: a.fibreG + b.fibreG)
    }
}

extension PlannedMeal {
    /// The servings `uid` eats: their portion in a household plan, else one; nil when they eat none, or only the
    /// children do.
    public func servings(for uid: String) -> Double? {
        if childOnly { return nil }
        if portions.isEmpty { return 1 }
        let n = portions.first { $0.uid == uid }?.servings ?? 0
        return n > 0 ? n : nil
    }

    /// The first meal of `log` on `day` that is this one by name: "I had this", or one told to the coach with the dish's
    /// name in its words or as an item.
    public func had(on day: DayKey, in log: [(id: String, meal: Meal)]) -> (id: String, meal: Meal)? {
        let name = sameName(name)
        return log.filter { entry in
            entry.meal.day == day.text
                && (sameName(entry.meal.text).contains(name) || entry.meal.items.contains { sameName($0.name) == name })
        }
        .min { $0.meal.atMs < $1.meal.atMs }
    }
}
