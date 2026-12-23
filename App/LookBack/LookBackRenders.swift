import Actions
import Kit
import SwiftUI

enum LookBackRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("look-back", seed: .longHistory, prepare: PatternsRenders.held) { journal in
                LookBackScreen().environment(PatternsRenders.seeded(journal))
            },
            RenderCase("look-back-end", seed: .longHistory, prepare: PatternsRenders.held) { journal in
                LookBackScreen().environment(PatternsRenders.changing(journal)).defaultScrollAnchor(.bottom)
            },
            RenderCase("mark-date") { _ in MarkDateFlow() },
            RenderCase("year", seed: .longHistory, prepare: { await weighIns($0) }) { _ in YearScreen(year: nil) },
            RenderCase("year-nothing-logged", seed: .noEntries) { _ in YearScreen(year: nil) },
            RenderCase("year-habit-card", seed: .longHistory) { _ in YearCardAlone(card: 2) },
            RenderCase("year-weigh-ins-card", seed: .longHistory, prepare: { await weighIns($0) }) { _ in YearCardAlone(card: -1) },
        ]
            + First.cases("first-look-back", seed: .longHistory, prepare: PatternsRenders.held) { journal in
                LookBackScreen().environment(PatternsRenders.changing(journal))
            }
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

/// One of the year's cards at the top of its page, so a render shows what the page holds below the fold. A negative
/// `card` counts from the end.
private struct YearCardAlone: View {
    let card: Int
    @Environment(JournalModel.self) private var journal
    @Environment(SettingsModel.self) private var settings
    @State private var read: YearRead?

    var body: some View {
        Page("Look back", back: {}) {
            if let summary = read?.summary {
                let cards = summary.cards
                YearCardView(card: cards[(card + cards.count) % cards.count], summary: summary, units: settings.units)
            }
        }
        .task { read = await YearRead.load(journal.today.year, journal: journal) }
    }
}
