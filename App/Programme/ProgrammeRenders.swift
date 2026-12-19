import SwiftUI

enum ProgrammeRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("start-week", seed: .switchBuild) { _ in StartWeekFlow() },
        ]
    }
}
