import SwiftUI

enum ProgressRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("training-progress", seed: .switchBuild) { _ in ProgressScreen() },
        ]
    }
}
