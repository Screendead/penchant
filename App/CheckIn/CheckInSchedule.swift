import Engine
import Foundation

/// The check-in's moments: when the next comes, inside the window and the day's budget from Settings
/// (`checkInPace`, `checkInWindowStart`, `checkInWindowEnd`, `bedtime`). It schedules each as a `.checkIn`
/// notification through `Notifying` and publishes the day's moments as `journal.checkInFacts` for the Needs.
@MainActor struct CheckInSchedule {
    let journal: JournalModel
    let settings: SettingsModel
    let notifier: any Notifying

    /// Brings notifications and `journal.checkInFacts` into line with the settings. Call on launch and whenever
    /// `settings.revision` changes.
    func refresh() async {}
}
