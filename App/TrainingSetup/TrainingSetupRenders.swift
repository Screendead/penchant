import SwiftUI

enum TrainingSetupRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("training-setup") { _ in TrainingSetupFlow() },
        ]
    }
}
