import Actions
import SwiftUI

enum ByHandRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("day-note") { journal in DayNoteFlow(day: journal.day) },
            RenderCase("day-note-written", prepare: writeNote) { journal in DayNoteFlow(day: journal.today) },
            RenderCase("day-note-tags") { journal in DayNoteFlow(day: journal.day, start: .tags) },
            RenderCase("day-note-tags-picked", prepare: writeNote) { journal in
                DayNoteFlow(day: journal.today, start: .tags)
            },
            RenderCase("weight") { _ in WeightFlow() },
            RenderCase("weight-last", prepare: { journal in
                let at = journal.clock().addingTimeInterval(-3 * 86_400)
                await journal.run(WeightLog.self, .init(value: 82.4, unit: .kilograms, at: at))
                journal.dismissOffer()
                try? await Task.sleep(for: .milliseconds(200))
            }) { _ in WeightFlow() },
            RenderCase("weight-tape") { _ in WeightFlow(start: .tape) },
            RenderCase("workout") { _ in WorkoutFlow() },
            RenderCase("workout-when") { _ in WorkoutFlow(start: .when) },
            RenderCase("workout-distance") { _ in WorkoutFlow(start: .distance, km: 5) },
            RenderCase("workout-effort") { _ in WorkoutFlow(start: .effort, km: 5) },
            RenderCase("workout-confirm") { _ in WorkoutFlow(start: .confirm, km: 5, effort: 15) },
        ]
    }

    @MainActor private static func writeNote(_ journal: JournalModel) async {
        let text = "Wedding in town. Left before the speeches, home by 11."
        await journal.run(DayNoteSet.self, .init(day: journal.today.text, text: text, tags: ["With friends", "Out"]))
        journal.dismissOffer()
        try? await Task.sleep(for: .milliseconds(200))
    }
}
