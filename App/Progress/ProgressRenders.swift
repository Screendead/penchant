import Actions
import Kit
import Store
import SwiftUI

enum ProgressRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("training-progress", seed: .switchBuild, prepare: seed) { _ in ProgressScreen() },
            RenderCase("training-progress-empty", seed: .switchBuild) { _ in ProgressScreen() },
            RenderCase("training-session-log", seed: .switchBuild, prepare: seed) { _ in
                SessionLogScreen(logID: "seed-session-14")
            },
            RenderCase("training-set-fix", seed: .switchBuild, prepare: seed) { _ in
                SetFixSheet(
                    fix: SetFix(
                        logID: "seed-session-14", step: 0, set: 1, name: "Goblet squat",
                        current: SetLog(step: 0, reps: 12, kg: 20)),
                    save: { _ in })
            },
            RenderCase("training-progress-card", seed: .switchBuild, prepare: seed) { _ in
                VStack { ProgressCard() }.padding(Space.gutter).frame(maxHeight: .infinity).ground()
            },
            RenderCase("training-medal-card", seed: .switchBuild) { _ in
                VStack(spacing: Space.l) {
                    MedalCard(id: "pb-goblet-squat", detail: "Goblet squat, 14 reps at 22.5 kg")
                    MedalCard(id: "sessions-10", detail: nil)
                }
                .padding(Space.gutter).frame(maxHeight: .infinity).ground()
            },
        ]
            + First.cases("themed-progress", seed: .switchBuild, prepare: seed) { _ in ProgressScreen() }
            + First.cases("themed-session-log", seed: .switchBuild, prepare: seed) { _ in SessionLogScreen(logID: "seed-session-14") }
    }

    @MainActor static func seed(_ journal: JournalModel) async {
        let state = await SessionRecordSeed.seed(
            journal.runner, uid: PreviewJournal.uid, today: journal.today, now: journal.clock(), timeZone: journal.timeZone)
        // Through the concrete store: `Journal.applyCoachState` is not a protocol requirement, so a call on the
        // existential reaches the throwing default.
        if let state, let store = await journal.runner.journal as? PreviewStore {
            try? await store.applyCoachState(state, basedOn: nil, action: "seed")
        }
        try? await Task.sleep(for: .milliseconds(300))
    }
}
