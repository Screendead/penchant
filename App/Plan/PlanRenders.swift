import SwiftUI

enum PlanRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("training-place", seed: .switchBuild) { _ in Placed(.training) { Shell() } },
            RenderCase("training-plan", seed: .switchBuild) { _ in PlanScreen() },
        ]
    }
}
