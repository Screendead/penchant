import Engine
import Store
import SwiftUI

enum DinnersRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("dinners-eating", seed: .mealWeek) { _ in DinnersFlow(week: PreviewJournal.today.monday) },
            RenderCase("dinner-time", seed: .mealWeek) { _ in DinnerTimeFlow() },
            RenderCase("recipe", seed: .mealWeek) { _ in
                let today = PreviewJournal.today
                let ref = PlannedMealRef(
                    week: today.monday.text, day: today.text, slot: .dinner, name: MealWeekSeed.dinners[today.weekdayIndex])
                RecipeScreen(planID: today.monday.text, mealID: ref.id)
            },
            RenderCase("recipe-not-shared", seed: .switchBuild) { _ in RecipeScreen(planID: "x", mealID: "y") },
        ]
    }
}
