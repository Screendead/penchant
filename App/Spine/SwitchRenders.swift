import SwiftUI

/// The bar with every place, and the switch build's seed with nothing drawn over it.
enum SwitchRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("switch-bar-four-places", seed: .switchBuild) { _ in Placed(.today) { Shell() } },
            RenderCase("switch-bar-habits-only") { _ in Placed(.today) { Shell() } },
        ]
    }
}
