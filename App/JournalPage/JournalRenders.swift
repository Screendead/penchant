import SwiftUI

enum JournalRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("journal", seed: .longHistory) { _ in JournalScreen() },
            RenderCase("journal-empty", seed: .noEntries) { _ in JournalScreen() },
            RenderCase("journal-search", seed: .longHistory) { _ in JournalScreen(query: "work") },
            RenderCase("journal-search-feeling", seed: .longHistory) { _ in JournalScreen(query: "anxious") },
            RenderCase("journal-search-date", seed: .longHistory) { _ in JournalScreen(query: "18 November") },
        ]
    }
}
