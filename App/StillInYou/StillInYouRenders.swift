import SwiftUI

enum StillInYouRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("still-in-you", seed: .longHistory) { _ in StillInYouScreen() },
            RenderCase("still-in-you-no-strength") { _ in StillInYouScreen() },
        ]
    }
}
