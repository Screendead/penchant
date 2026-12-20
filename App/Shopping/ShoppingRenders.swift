import SwiftUI

enum ShoppingRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("shopping", seed: .mealWeek) { _ in ShoppingScreen() },
            RenderCase("shopping-empty", seed: .switchBuild) { _ in ShoppingScreen() },
            RenderCase("shop-log", seed: .mealWeekAlone) { _ in ShopFlow(shopID: nil) },
        ]
    }
}
