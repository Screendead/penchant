import SwiftUI

enum LookBackRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("look-back", seed: .longHistory) { journal in
                LookBackScreen().environment(PatternsRenders.seeded(journal))
            },
            RenderCase("mark-date") { _ in MarkDateFlow() },
            RenderCase("year", seed: .longHistory) { _ in YearScreen(year: nil) },
        ]
    }
}
