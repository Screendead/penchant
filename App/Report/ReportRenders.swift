import SwiftUI

enum ReportRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("report-habits", seed: .longHistory) { _ in ReportFlow(habitID: nil) },
            RenderCase("report-preview", seed: .longHistory) { journal in
                ReportFlow(habitID: journal.activeHabits.first?.id, startingAt: 2)
            },
        ]
    }
}
