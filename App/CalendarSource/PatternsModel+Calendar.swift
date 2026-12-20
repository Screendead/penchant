import Foundation

extension PatternsModel {
    /// Raises the system's sheet; once allowed, the report runs again at once so a card waiting for busy times
    /// needs no second tap.
    func askForCalendar(_ journal: JournalModel) async {
        calendarAccess = await calendar.ask()
        if calendarAccess == .allowed { await runReport(journal, force: true) }
    }
}
