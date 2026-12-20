import SwiftUI

enum KitchenRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("kitchen", seed: .mealWeek) { _ in KitchenScreen() },
            RenderCase("kitchen-empty", seed: .switchBuild) { _ in KitchenScreen() },
            RenderCase("kitchen-item", seed: .mealWeek) { _ in KitchenItemFlow(itemID: nil) },
        ]
    }
}
