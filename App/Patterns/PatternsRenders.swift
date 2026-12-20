import Engine
import Store
import SwiftUI

enum PatternsRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("patterns", seed: .longHistory) { journal in
                PatternsScreen().environment(seeded(journal))
            },
            RenderCase("patterns-habit", seed: .longHistory) { journal in
                PatternsScreen(habitID: journal.activeHabits.first?.id).environment(seeded(journal))
            },
            RenderCase("patterns-new-journal") { _ in PatternsScreen() },
        ]
    }

    /// A model holding two marked dates, one of them about the first habit.
    @MainActor static func seeded(_ journal: JournalModel) -> PatternsModel {
        let today = journal.today
        return PatternsModel(
            report: nil,
            markers: [
                DateMarker(id: "m1", day: today.adding(days: -45), name: "New job"),
                DateMarker(id: "m2", day: today.adding(days: -80), name: "Moved house", habitID: journal.activeHabits.first?.id),
            ],
            calls: [
                WeekCalls(week: today.monday.adding(days: -7), guesses: journal.activeHabits.prefix(1).map {
                    CallGuess(habitID: $0.id, low: 8, high: 10, madeOn: today.monday.adding(days: -7))
                })
            ],
            lastWeekBuilt: today.monday.adding(days: -7))
    }
}
