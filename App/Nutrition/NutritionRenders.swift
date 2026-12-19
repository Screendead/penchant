import SwiftUI

enum NutritionRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("food-place", seed: .switchBuild) { _ in Placed(.food) { Shell() } },
            RenderCase("food-day", seed: .switchBuild) { _ in FoodDayScreen(day: PreviewJournal.today) },
        ]
    }
}
