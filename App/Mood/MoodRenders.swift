import SwiftUI

enum MoodRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("mood") { _ in MoodFlow() },
            RenderCase("mood-edit", seed: .fullDay) { journal in MoodFlow(editing: journal.moods.last?.id ?? "") },
        ]
    }
}
