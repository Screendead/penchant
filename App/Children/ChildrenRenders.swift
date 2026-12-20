import Engine
import SwiftUI

enum ChildrenRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("children", seed: .mealWeek) { _ in ChildrenScreen() },
            RenderCase("child", seed: .mealWeek) { _ in ChildScreen(childID: MealWeekSeed.child) },
            RenderCase("child-edit", seed: .mealWeek) { _ in ChildEditFlow(childID: nil) },
            RenderCase("ladder-step", seed: .mealWeek) { _ in LadderStepFlow(childID: MealWeekSeed.child) },
            RenderCase("need-ladder-confirm", seed: .mealWeek) { _ in
                LadderConfirmPage(childID: MealWeekSeed.child, done: {})
            },
        ]
    }
}
