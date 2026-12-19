import SwiftUI

enum MoodRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("mood-wheel") { _ in MoodFlow() },
            RenderCase("mood-feeling") { _ in MoodFlow(start: .init(family: "fear", feeling: "stressed")) },
            RenderCase("mood-find") { _ in MoodFlow(start: .init(find: "knackered")) },
            RenderCase("mood-strength") { _ in MoodFlow(start: .init(word: "tense")) },
            RenderCase("mood-edit", seed: .fullDay) { journal in MoodFlow(editing: journal.moods.last?.id ?? "") },
        ]
    }
}
