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
        ]
    }

    @MainActor static func seed(_ journal: JournalModel) async {
        await SessionRecordSeed.seed(
            journal.runner, uid: PreviewJournal.uid, today: journal.today, now: journal.clock(), timeZone: journal.timeZone)
        try? await Task.sleep(for: .milliseconds(300))
    }
}
