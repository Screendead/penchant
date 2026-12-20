import SwiftUI

/// The spine's own pages for the meal plan and the household.
enum MealPlanRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("food-settings", seed: .mealWeek) { _ in FoodSettingsScreen() },
            RenderCase("food-settings-alone", seed: .mealWeekAlone) { _ in FoodSettingsScreen() },
        ]
    }
}
