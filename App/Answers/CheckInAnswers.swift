import Actions
import Foundation
import Wire

/// A check-in answered where it arrives: a notification's button, the Next widget or the Watch.
@MainActor enum CheckInAnswers {
    /// The check-in the Next widget and the Watch may show now, with its window; nil when none is open.
    static func due(journal: JournalModel, settings: SettingsModel) -> DueCheckIn? { nil }

    /// Writes one answer, 0 to 5, sealed in the app's process. Until this is built it opens the check-in in the
    /// app instead.
    static func answer(promptID: String, answer: Int32, at: Date, journal: JournalModel, app: AppModel) async
        -> SurfaceOutcome
    {
        app.navigator.start(.checkIn(promptID: promptID))
        return SurfaceOutcome(result: .refused, words: "Open Penchant to answer.", request: nil)
    }
}
