import Engine
import Store
import SwiftUI

enum PlayerRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("player", seed: .switchBuild, prepare: { hold($0, after: 10) }) { _ in PlayerScreen().environment(host) },
            RenderCase("player-set", seed: .switchBuild, prepare: { hold($0, strength: true, after: 10) }) { _ in
                PlayerScreen().environment(host)
            },
            RenderCase("player-paused", seed: .switchBuild, prepare: { hold($0, after: 20, paused: true) }) { _ in
                PlayerScreen().environment(host)
            },
            RenderCase("player-set-neon", seed: .switchBuild, theme: .neon, time: 0.6, prepare: { hold($0, strength: true, after: 10) }) { _ in
                PlayerScreen().environment(host)
            },
            RenderCase("player-set-terminal", seed: .switchBuild, theme: .terminal, time: 0.6, prepare: { hold($0, strength: true, after: 10) }) { _ in
                PlayerScreen().environment(host)
            },
            RenderCase("player-none", seed: .switchBuild) { _ in PlayerScreen() },
            RenderCase("player-feedback", seed: .switchBuild) { _ in SessionFeedbackFlow(logID: "s-1") },
            RenderCase("player-morning", seed: .switchBuild) { _ in MorningCheckFlow(logID: "s-1") },
            RenderCase("player-lock", seed: .switchBuild, size: CGSize(width: 360, height: 160)) { _ in
                SessionActivityView(
                    state: .init(title: "Lower body", step: "Goblet squat", stepIndex: 3, steps: 14, paused: true))
            },
        ]
    }

    /// The render run's own host; the app's is empty in previews.
    @MainActor static let host = SessionHost()

    /// A run of the first week's plan, moved on `after` seconds.
    @MainActor static func hold(_ journal: JournalModel, strength: Bool = false, after: TimeInterval, paused: Bool = false) {
        let plans = weekSessions(1, equipment: [], cardio: .walking)
        guard let plan = plans.first(where: { ($0.kind == .strength) == strength }) ?? plans.first else { return }
        let start = journal.clock().addingTimeInterval(-after)
        var run = SessionRun(id: "render", ref: nil, plan: plan, startedAt: start)
        if paused { run.apply(.pause, at: journal.clock()) }
        run.pass(at: journal.clock())
        host.hold(run)
    }
}
