import SwiftUI

enum MoodHistoryRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("mood-history", seed: .longHistory) { _ in MoodHistoryScreen() },
            RenderCase("mood-history-empty") { _ in MoodHistoryScreen() },
        ]
    }
}
