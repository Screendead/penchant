import SwiftUI

enum CheckInRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("check-in", seed: .needsDue) { _ in CheckInFlow(promptID: PreviewJournal.checkInPromptID) },
            RenderCase("check-in-mood", seed: .needsDue) { _ in
                CheckInFlow(promptID: PreviewJournal.checkInPromptID, answered: true)
            },
            RenderCase("check-in-closed") { _ in CheckInFlow(promptID: PreviewJournal.checkInPromptID) },
            RenderCase("settings-reminders") { _ in RemindersScreen() },
            RenderCase("settings-reminders-all-off", prepare: { _ in }) { _ in AllOff() },
            RenderCase("settings-reminders-pace") { _ in RemindersScreen(editing: .pace) },
            RenderCase("settings-reminders-window") { _ in RemindersScreen(editing: .window) },
        ]
    }

    /// Reminders after "Turn off all reminders".
    private struct AllOff: View {
        @Environment(SettingsModel.self) private var settings
        var body: some View { RemindersScreen().onAppear { settings.turnOffAllReminders() } }
    }
}
