import Kit
import SwiftUI

enum MoodRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("mood-wheel") { _ in MoodFlow() },
            RenderCase("mood-wheel-neon", theme: .neon) { _ in MoodFlow() },
            RenderCase("mood-wheel-terminal", theme: .terminal) { _ in MoodFlow() },
            RenderCase("mood-word") { _ in MoodFlow(start: .init(draft: one, step: .word(0))) },
            RenderCase("mood-find") { _ in MoodFlow(start: .init(find: "knackered")) },
            RenderCase("mood-second") { _ in MoodFlow(start: .init(draft: one, step: .wheel(1))) },
            RenderCase("mood-more") { _ in MoodFlow(start: .init(draft: two, step: .more)) },
            RenderCase("mood-edit", seed: .fullDay) { journal in MoodFlow(editing: journal.moods.last?.id ?? "") },
            RenderCase("mood-checkin") { _ in
                MoodPages(.log(via: .checkIn, entryID: nil, at: nil), page: 1, of: 2, done: {})
            },
        ]
    }

    private static let one = MoodDraft(feelings: [.init(family: "fear", word: "tense", strength: 4)])
    private static let two = MoodDraft(feelings: one.feelings + [.init(family: "sadness", strength: 2)], about: ["work"])
}
