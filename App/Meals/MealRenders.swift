import SwiftUI

enum MealRenders {
    static let panel = LabelFields(
        name: "Oat So Simple", lines: [],
        per100: ["kcal": 368, "fatG": 7.6, "satFatG": 1.4, "carbG": 58, "sugarG": 1.1, "fibreG": 9.1, "proteinG": 11, "saltG": 0.02],
        perServing: ["kcal": 101, "fatG": 2.1, "satFatG": 0.4, "carbG": 16, "sugarG": 0.3, "fibreG": 2.5, "proteinG": 3, "saltG": 0.01],
        servingAmount: 27)

    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("meal-what", seed: .switchBuild) { _ in MealFlow(day: PreviewJournal.today) },
            RenderCase("meal-split", seed: .switchBuild) { _ in
                MealFlow(day: PreviewJournal.today, typed: "porridge at 8, soup at 1, curry at 7")
            },
            RenderCase("meal-edit", seed: .switchBuild) { _ in MealFlow(editing: "seed-meal") },
            RenderCase("meal-edit-items", seed: .mealWeekAlone, prepare: LivedIn.food) { journal in
                MealFlow(editing: journal.meals.last { !$0.meal.items.isEmpty }?.id ?? "")
            },
            RenderCase("meal-label", seed: .switchBuild) { _ in
                LabelFlow(target: .log(day: PreviewJournal.today), start: .meal, fields: panel)
            },
        ]
    }
}
