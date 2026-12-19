import SwiftUI

enum CheckInRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("check-in", seed: .needsDue) { _ in CheckInFlow(promptID: PreviewJournal.checkInPromptID) },
            RenderCase("settings-reminders") { _ in RemindersScreen() },
        ]
    }
}
