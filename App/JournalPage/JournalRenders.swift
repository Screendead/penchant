import SwiftUI

enum JournalRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("journal", seed: .longHistory) { _ in JournalScreen() },
            RenderCase("journal-empty", seed: .noEntries) { _ in JournalScreen() },
        ]
    }
}
