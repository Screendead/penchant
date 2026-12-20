import SwiftUI

/// The bar with History in it: three places for habits only, five with Training and Food.
enum HistoryRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("history-bar-three-places") { _ in Placed(.today) { Shell() } },
            RenderCase("history-bar-five-places", seed: .switchBuild) { _ in Placed(.today) { Shell() } },
            RenderCase("history-bar-five-places-terminal", seed: .switchBuild, theme: .terminal, time: 2.3) { _ in
                Placed(.today) { Shell() }
            },
            RenderCase("history-bar-five-places-neon", seed: .switchBuild, theme: .neon, time: 2.3) { _ in
                Placed(.today) { Shell() }
            },
        ]
    }
}
