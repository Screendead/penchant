import SwiftUI

enum UrgeRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("urge") { _ in UrgeFlow(habitID: nil) },
            RenderCase("urge-still-there", seed: .needsDue) { journal in StillThereFlow(urgeID: journal.urges.last?.id ?? "") },
        ]
    }
}
