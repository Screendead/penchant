import Foundation

/// A planned meal that holds a confirmed milk form, for a dish picked by hand to copy (`mealPlan.editMeal`'s
/// `formFrom`).
public struct FormSource: Equatable, Sendable {
    public var planID: String
    public var mealID: String
    public var meal: PlannedMeal
    public var form: String
}

public enum CarriedForm {
    /// The ingredients a form depends on: amounts and units change no milk form.
    public static func sameRecipe(_ a: PlannedMeal, _ b: PlannedMeal) -> Bool {
        Set(a.ingredients.map { sameName($0.name) }) == Set(b.ingredients.map { sameName($0.name) })
    }

    /// The first meal named like `name`, oldest week first, whose plan's extras hold a milk form for it: one with the
    /// same ingredients as `recipe` before any other, since a form belongs to the recipe it was set for.
    public static func source(named name: String, recipe: PlannedMeal?, plans: [(id: String, plan: MealPlan, extras: MealExtras?)])
        -> FormSource?
    {
        var first: FormSource?
        for p in plans.sorted(by: { $0.plan.weekStart < $1.plan.weekStart }) {
            guard let extras = p.extras else { continue }
            for (ref, meal) in PlannedMealRef.all(in: p.plan) where meal.leftover == nil && sameName(meal.name) == sameName(name) {
                guard let form = extras[ref.id]?.milkForm else { continue }
                let found = FormSource(planID: p.id, mealID: ref.id, meal: meal, form: form)
                if let recipe, sameRecipe(meal, recipe) { return found }
                if first == nil { first = found }
            }
        }
        return first
    }
}
