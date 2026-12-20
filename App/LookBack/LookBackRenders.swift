import Actions
import SwiftUI

enum LookBackRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("look-back", seed: .longHistory) { journal in
                LookBackScreen().environment(PatternsRenders.seeded(journal))
            },
            RenderCase("mark-date") { _ in MarkDateFlow() },
            RenderCase("year", seed: .longHistory, prepare: { await weighIns($0) }) { _ in YearScreen(year: nil) },
            RenderCase("year-nothing-logged", seed: .noEntries) { _ in YearScreen(year: nil) },
        ]
    }

    /// A weigh-in every four weeks of the year so far, drifting down, so the weigh-ins card draws.
    @MainActor private static func weighIns(_ journal: JournalModel) async {
        let now = journal.clock()
        for n in 1...11 {
            let kg = 86.2 - Double(n) * 0.35 + [0.3, -0.2, 0.1, 0.4][n % 4]
            await journal.run(
                WeightLog.self, .init(value: (kg * 10).rounded() / 10, unit: .kilograms, at: now.addingTimeInterval(-Double(n * 28) * 86_400)))
        }
        journal.dismissOffer()
    }
}
