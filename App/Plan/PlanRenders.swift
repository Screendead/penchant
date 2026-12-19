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
            RenderCase("training-need", seed: .switchBuild) { journal in
                if let need = journal.needs.needs.first(where: { $0.kind == .todaysSession }) {
                    TodaysSessionPage(need: need, done: {})
                }
            },
        ]
    }
}
