import Actions
import SwiftUI

enum UrgeRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("urge") { _ in UrgeFlow(habitID: nil) },
            RenderCase("urge-strength") { journal in UrgeFlow(habitID: journal.activeHabits.first?.id) },
            RenderCase("urge-outcome", seed: .needsDue, prepare: passedEarlier) { journal in
                let open = journal.urges.first { $0.content.outcome == nil }
                UrgeFlow(habitID: open?.viceID, urgeID: open?.id)
            },
            RenderCase("urge-still-there", seed: .needsDue) { journal in
                StillThereFlow(urgeID: journal.urges.last?.id ?? "")
            },
            RenderCase("urge-still-there-needs", seed: .needsDue) { journal in
                StillThereFlow(urgeID: journal.urges.last?.id ?? "", done: {})
                    .environment(\.walkThroughStep, WalkThroughStep(page: 1, pages: 3, back: {}, notNow: {}))
            },
        ]
    }

    /// A second urge this week, three hours ago, that passed: the outcome page's count line then has both parts.
    @MainActor private static func passedEarlier(_ journal: JournalModel) async {
        guard let habit = journal.urges.first?.viceID,
            let receipt = await journal.run(
                UrgeLog.self, .init(habitId: habit, level: 2, at: journal.clock().addingTimeInterval(-3 * 3600))),
            let id = receipt.refs.first(where: { $0.collection == .urges })?.id
        else { return }
        await journal.run(UrgeResolve.self, .init(urgeId: id, outcome: .passed))
    }
}
