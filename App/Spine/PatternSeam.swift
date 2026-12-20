import Engine
import Foundation
import Observation
import Store
import SwiftUI

// M6's seams: the kept report, the two new records and the calendar. Each is a protocol here with a memory or
// preview stand-in; the owners bring the real ones.

/// Marked dates and Call it's calls. The records owner brings the Firestore one with the collections' rules; until
/// then these live in memory and are gone at the next launch.
protocol LookBackRecords: Sendable {
    func markers() async -> [DateMarker]
    func calls() async -> [WeekCalls]
    func save(_ marker: DateMarker) async
    func remove(markerID: String) async
    func save(_ week: WeekCalls) async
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

    func save(_ marker: DateMarker) {
        held.removeAll { $0.id == marker.id }
        held.append(marker)
    }

    func remove(markerID: String) { held.removeAll { $0.id == markerID } }

    func save(_ week: WeekCalls) {
        weeks.removeAll { $0.week == week.week }
        weeks.append(week)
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
}

struct PreviewCalendar: CalendarSource {
    var state: CalendarAccess = .notAsked
    func access() -> CalendarAccess { state }
    func ask() async -> CalendarAccess { .allowed }
    func days(_ range: ClosedRange<DayKey>, in zone: TimeZone) async -> [CalendarDay] { [] }
}

/// What Patterns, Look back, the weekly card and Call it show. One per session, read from the environment.
@MainActor @Observable final class PatternsModel {
    /// The kept report; nil before the first run.
    private(set) var report: InsightsReport?
    private(set) var markers: [DateMarker] = []
    private(set) var calls: [WeekCalls] = []
    private(set) var letters: [SavedLetter] = []
    /// The latest week whose card was built, and the weeks whose card was opened.
    private(set) var lastWeekBuilt: DayKey?
    private(set) var weeksOpened: Set<DayKey> = []
    private(set) var calendarAccess: CalendarAccess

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

    func input(_ journal: JournalModel) -> InsightsInput {
        let days = JournalDays(
            dayModel: journal.days, habits: journal.habits.map(HabitInfo.init(habit:)),
            uses: journal.entries.map(HabitUse.init(entry:)))
        return InsightsInput(today: journal.today, journal: days, markers: markers, previous: report)
    }

    /// Reads the records and runs the engine off the main actor.
    func refresh(_ journal: JournalModel) async {
        markers = await records.markers()
        calls = await records.calls()
        let input = input(journal)
        report = await Task.detached(priority: .utility) { InsightsEngine.report(input) }.value
        let open = WeekWindow.open(at: journal.clock(), days: journal.days, lastBuilt: lastWeekBuilt)
        if let week = open.build { lastWeekBuilt = week }
    }

    /// The week whose card waits on the strip.
    var weekWaiting: DayKey? { lastWeekBuilt.flatMap { weeksOpened.contains($0) ? nil : $0 } }

    func opened(week: DayKey) { weeksOpened.insert(week) }

    func mark(_ marker: DateMarker) async {
        await records.save(marker)
        markers = await records.markers()
    }

    func unmark(_ id: String) async {
        await records.remove(markerID: id)
        markers = await records.markers()
    }

    func guess(_ guess: CallGuess, week: DayKey) async {
        let held = calls.first { $0.week == week.text } ?? WeekCalls(week: week, guesses: [])
        await records.save(held.setting(guess))
        calls = await records.calls()
    }

    func askForCalendar() async { calendarAccess = await calendar.ask() }
}
