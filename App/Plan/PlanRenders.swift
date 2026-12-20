import Actions
import SwiftUI

enum PlanRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("training-place", seed: .switchBuild) { _ in Placed(.training) { Shell() } },
            RenderCase("training-plan", seed: .switchBuild) { _ in PlanScreen() },
            RenderCase("training-today", seed: .switchBuild) { _ in Placed(.today) { Shell() } },
            RenderCase("training-session-page", seed: .switchBuild) { journal in
                if let ref = journal.scheduled(count: 7).compactMap(\.ref).first { PlannedSessionFlow(ref: ref) }
            },
            RenderCase("training-add-session", seed: .switchBuild) { _ in AddSessionFlow() },
            RenderCase("training-add-session-strength", seed: .switchBuild) { _ in
                AddSessionFlow().defaultScrollAnchor(.bottom)
            },
            // A move, then an added exercise.
            RenderCase("training-plan-changed-today", seed: .switchBuild, prepare: { journal in
                guard let ref = journal.scheduled(count: 7).compactMap(\.ref).first,
                    let lift = journal.addableStrength.first
                else { return }
                let to = journal.today.adding(days: 2).text
                await journal.run(SessionMove.self, .init(session: ref, to: to), confirmed: true)
                await journal.run(SessionAdd.self, .init(day: journal.today.adding(days: 3).text, activity: lift.id))
                journal.dismissOffer()
            }) { _ in ScrollToChanged() },
            RenderCase("training-need", seed: .switchBuild) { journal in
                if let need = journal.needs.needs.first(where: { $0.kind == .todaysSession }) {
                    TodaysSessionPage(need: need, done: {})
                }
            },
        ]
    }
}

/// The plan page scrolled to its foot, where "Changed today" sits.
private struct ScrollToChanged: View {
    var body: some View {
        PlanScreen().defaultScrollAnchor(.bottom)
    }
}
