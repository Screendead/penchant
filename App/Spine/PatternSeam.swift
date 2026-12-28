import Engine
import Foundation
import Observation
import Store
import SwiftUI

// M6's seams: the kept report, the two new records and the calendar. Each is a protocol here with a memory or
// preview stand-in for previews and renders; the app uses `JournalLookBackRecords` and `LiveCalendar`.

/// Marked dates and Call it's calls. Each write says whether it landed.
protocol LookBackRecords: Sendable {
    func markers() async -> [DateMarker]
    func calls() async -> [WeekCalls]
    func save(_ marker: DateMarker) async -> Bool
    func remove(markerID: String) async -> Bool
    func save(_ week: WeekCalls) async -> Bool
}

actor MemoryLookBackRecords: LookBackRecords {
    private var held: [DateMarker]
    private var weeks: [WeekCalls]

    init(markers: [DateMarker] = [], calls: [WeekCalls] = []) {
        held = markers
        weeks = calls
    }

    func markers() -> [DateMarker] { held.sorted { $0.day > $1.day } }
    func calls() -> [WeekCalls] { weeks.sorted { $0.week > $1.week } }

    func save(_ marker: DateMarker) -> Bool {
        held.removeAll { $0.id == marker.id }
        held.append(marker)
        return true
    }

    func remove(markerID: String) -> Bool {
        held.removeAll { $0.id == markerID }
        return true
    }

    func save(_ week: WeekCalls) -> Bool {
        weeks.removeAll { $0.week == week.week }
        weeks.append(week)
        return true
    }
}

enum CalendarAccess: Sendable { case notAsked, allowed, denied }

/// The calendar as the engine may read it: busy times and head counts, never a title or a name. Read each time the
/// engine runs; nothing of it is stored.
protocol CalendarSource: Sendable {
    func access() -> CalendarAccess
    /// Raises the system's full-access sheet.
    func ask() async -> CalendarAccess
    func days(_ range: ClosedRange<DayKey>, in zone: TimeZone) async -> [CalendarDay]
    /// When something is on, all-day events left out: times and nothing else.
    func busy(from: Date, to: Date) async -> [DateInterval]
    /// Whether an event of a quarter of an hour or more ended in the hour before `at`. Never asks for access; none is no.
    func meetingEnded(before at: Date) async -> Bool
}

extension CalendarSource {
    func meetingEnded(before at: Date) async -> Bool { false }
}

struct PreviewCalendar: CalendarSource {
    var state: CalendarAccess = .notAsked
    func access() -> CalendarAccess { state }
    func ask() async -> CalendarAccess { .allowed }
    var spans: [DateInterval] = []
    func days(_ range: ClosedRange<DayKey>, in zone: TimeZone) async -> [CalendarDay] { [] }
    func busy(from: Date, to: Date) async -> [DateInterval] { spans }
}

/// What Patterns, Look back, the weekly card and Call it show. One per signed-in person, read from the environment.
/// It holds state only: each owner's methods are an extension in that owner's own file.
@MainActor @Observable final class PatternsModel {
    /// The kept report; nil before the first run.
    var report: InsightsReport?
    var markers: [DateMarker] = []
    var calls: [WeekCalls] = []
    var letters: [SavedLetter] = []
    /// The latest week whose card was built, and the weeks whose card was opened.
    var lastWeekBuilt: DayKey?
    var weeksOpened: Set<DayKey> = []
    /// Weeks that finished with no open before the next one did: no grade.
    var weeksSkipped: Set<DayKey> = []
    var calendarAccess: CalendarAccess
    /// The coach's words on each week's card.
    @ObservationIgnored var weekWords: [DayKey: String] = [:]

    @ObservationIgnored let records: any LookBackRecords
    @ObservationIgnored let calendar: any CalendarSource

    init(records: any LookBackRecords = MemoryLookBackRecords(), calendar: any CalendarSource = PreviewCalendar()) {
        self.records = records
        self.calendar = calendar
        calendarAccess = calendar.access()
    }

    /// For renders: a model already holding what a page shows.
    convenience init(report: InsightsReport?, markers: [DateMarker] = [], calls: [WeekCalls] = [], lastWeekBuilt: DayKey? = nil) {
        self.init(records: MemoryLookBackRecords(markers: markers, calls: calls))
        self.report = report
        self.markers = markers
        self.calls = calls
        self.lastWeekBuilt = lastWeekBuilt
    }
}
