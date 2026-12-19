import SwiftUI

enum PlayerRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("player", seed: .switchBuild) { _ in PlayerScreen() },
        ]
    }
}
