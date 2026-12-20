import SwiftUI

enum MoodHistoryRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("mood-history", seed: .longHistory) { _ in MoodHistoryScreen() },
            RenderCase("mood-history-named", seed: .longHistory) { _ in MoodHistoryScreen(namesLatest: true) },
            RenderCase("mood-history-terminal", seed: .longHistory, theme: .terminal, time: 2.3) { _ in
                OnMoodHistory { RootView() }
            },
            RenderCase("mood-history-whole", seed: .longHistory, size: CGSize(width: 402, height: 2000)) { _ in
                MoodHistoryScreen()
            },
            RenderCase("mood-history-empty") { _ in MoodHistoryScreen() },
        ]
    }
}

/// The app's own chrome with History › Mood pushed, so a skin draws its ground behind the page.
private struct OnMoodHistory<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(Navigator.self) private var navigator

    var body: some View {
        content.onAppear {
            navigator.show(.history)
            navigator.path = [.moodHistory]
        }
    }
}
