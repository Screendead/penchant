import Kit
import SwiftUI

enum MoodRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("mood-wheel") { _ in MoodFlow() },
            RenderCase("mood-wheel-neon", theme: .neon) { _ in MoodFlow() },
            RenderCase("mood-wheel-terminal", theme: .terminal) { _ in MoodFlow() },
            RenderCase("mood-feeling") { _ in MoodFlow(start: .init(family: "fear", feeling: "stressed")) },
            RenderCase("mood-find") { _ in MoodFlow(start: .init(find: "knackered")) },
            RenderCase("mood-strength") { _ in MoodFlow(start: .init(word: "tense")) },
            RenderCase("mood-also") { _ in MoodFlow(start: .init(word: "tense", askAlso: true)) },
            RenderCase("mood-mixed") { _ in MoodFlow(start: .init(word: "tense", also: "tired")) },
            RenderCase("mood-edit", seed: .fullDay) { journal in MoodFlow(editing: journal.moods.last?.id ?? "") },
            RenderCase("mood-checkin") { _ in
                MoodPages(
                    via: .checkIn, leave: FlowAction("Close") {}, page: 1, of: 2, eyebrow: "Check-in", back: {},
                    done: {})
            },
        ]
    }
}
