import SwiftUI

enum ByHandRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("day-note") { journal in DayNoteFlow(day: journal.day) },
            RenderCase("weight") { _ in WeightFlow() },
            RenderCase("workout") { _ in WorkoutFlow() },
        ]
    }
}
