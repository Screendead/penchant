import Engine
import Store
import SwiftUI

enum MealWeekRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("meal-week", seed: .mealWeek) { _ in MealWeekScreen() },
            RenderCase("meal-week-alone", seed: .mealWeekAlone) { _ in MealWeekScreen() },
            RenderCase("meal-week-empty", seed: .switchBuild) { _ in MealWeekScreen() },
            RenderCase("plan-slot", seed: .mealWeekAlone) { _ in
                PlanSlotFlow(day: PreviewJournal.today.adding(days: 1), slot: MealSlot.dinner.rawValue)
            },
            RenderCase("plan-slot-child", seed: .mealWeek) { _ in PlanSlotFlow(day: PreviewJournal.today, slot: MealSlot.dinner.rawValue) },
            RenderCase("need-tonight", seed: .mealWeek) { _ in TonightPage(done: {}) },
            RenderCase("need-tonight-alone", seed: .mealWeekAlone) { _ in TonightPage(done: {}) },
            RenderCase("need-tonight-offline", seed: .mealWeek) { _ in TonightPage(done: {}, line: MealWeekWords.kitchenLeft) },
            RenderCase("food-place-plan", seed: .mealWeek) { _ in Placed(.food) { Shell() } },
        ]
    }
}
