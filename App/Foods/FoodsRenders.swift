import Actions
import SwiftUI

enum FoodsRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("foods", seed: .switchBuild, prepare: seed) { _ in Placed(.food) { FoodsScreen() } },
            RenderCase("foods-empty", seed: .switchBuild) { _ in Placed(.food) { FoodsScreen() } },
            RenderCase("food-new", seed: .switchBuild) { _ in FoodEditFlow(foodID: nil) },
            RenderCase("food-basis", seed: .switchBuild, prepare: seed) { _ in
                FoodEditFlow(foodID: "Oat milk", page: 1)
            },
            RenderCase("food-figures", seed: .switchBuild, prepare: seed) { _ in
                FoodEditFlow(foodID: "Greek yoghurt", page: 2)
            },
        ]
    }

    /// Three foods through the real action: a label's, one per serving, and the coach's estimate.
    @MainActor static func seed(_ journal: JournalModel) async {
        let foods: [FoodSave.Input] = [
            .init(
                name: "Greek yoghurt", brand: "Fage",
                figures: .init(
                    unit: "g", basis: 100,
                    nutrients: ["kcal": 93, "proteinG": 9, "carbG": 3.8, "sugarG": 3.8, "fatG": 5, "satFatG": 3.2, "saltG": 0.1]),
                serving: 170),
            .init(
                name: "Oat milk", figures: .init(unit: "ml", basis: 250, nutrients: ["kcal": 115, "proteinG": 2.5, "carbG": 16.5, "fatG": 3.8]),
                serving: 250),
            .init(
                name: "Chicken thigh, cooked",
                figures: .init(unit: "g", basis: 100, nutrients: ["kcal": 210, "proteinG": 26, "fatG": 11.5]),
                source: "estimate"),
        ]
        for input in foods { await journal.run(FoodSave.self, input, confirmed: true) }
        journal.dismissOffer()
        try? await Task.sleep(for: .milliseconds(200))
    }
}
