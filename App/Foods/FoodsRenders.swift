import SwiftUI

enum FoodsRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("foods", seed: .switchBuild) { _ in Placed(.food) { FoodsScreen() } },
        ]
    }
}
