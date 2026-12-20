import SwiftUI

enum LetterRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("letter-write") { _ in LetterFlow(span: .thisYear) },
            RenderCase("letter-deleted") { _ in LetterScreen(letterID: "gone") },
        ]
    }
}
