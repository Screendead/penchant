import Foundation

extension PatternsModel {
    func askForCalendar() async { calendarAccess = await calendar.ask() }
}
