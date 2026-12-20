import Engine
import Foundation
import Store

/// When the report last ran for this journal, and whether a run is under way. One per opened journal, so a second
/// account never inherits the first one's clock.
@MainActor final class ReportUpkeep {
    var ranAt: Date?
    var running = false
}

/// The kept report: what the engine reads and when it runs.
extension PatternsModel {
    /// A run at most this often while the app is in use; launch after a sync always runs.
    static let reportEvery: TimeInterval = 3600
    /// Calendar busy times are read back this far each run, and never stored.
    static let calendarDays = 180

    /// The window the journal holds, for what a page computes in passing (a marked date's four weeks).
    func input(_ journal: JournalModel) -> InsightsInput {
        let days = JournalDays(
            dayModel: journal.days, habits: journal.habits.map(HabitInfo.init(habit:)),
            uses: journal.entries.map(HabitUse.init(entry:)))
        return InsightsInput(today: journal.today, journal: days, markers: markers, previous: report)
    }

    /// The whole journal, as the engine reads it: every entry, urge and session from the journal's floor, and the
    /// calendar's busy times while it is connected.
    func wholeInput(_ journal: JournalModel) async -> InsightsInput {
        let entries = await journal.allEntries()
        let urges = await journal.allRecords(.urges).compactMap(\.urge)
        let logs = await journal.allRecords(.trainingSessions).compactMap(\.sessionLog)
        let days = JournalDays(
            dayModel: journal.days, habits: journal.habits.map(HabitInfo.init(habit:)), uses: entries.map(HabitUse.init(entry:)))
        var calendar: [CalendarDay]?
        if calendarAccess == .allowed {
            let today = journal.today
            let read = await self.calendar.days(today.adding(days: 1 - Self.calendarDays)...today, in: journal.timeZone)
            // An empty read is a calendar that gave nothing, not one with no busy time.
            calendar = read.isEmpty ? nil : read
        }
        let moments: [UrgeMoment] = urges.map { urge in
            let outcome: UrgeMoment.Outcome = switch urge.content.outcome {
            case .passed: .passed
            case .hadOne: .hadOne
            case .stillThere, nil: .unknown
            }
            return UrgeMoment(habitID: urge.viceID, at: urge.createdAt.date, strength: Int(urge.content.strength ?? 0), outcome: outcome)
        }
        let sessions: [SessionMoment] = logs.compactMap { log in
            guard let day = DayKey(parsing: log.plannedFor) else { return nil }
            let state: SessionMoment.State = switch log.outcome {
            case .skipped: .skipped
            case .partial: .partial
            default: .done
            }
            return SessionMoment(day: day, state: state)
        }
        return InsightsInput(
            today: journal.today, journal: days, urges: moments, sessions: sessions, calendar: calendar, markers: markers,
            previous: report)
    }

    /// Reads the records the pages show. The report runs on its own schedule (`runReport`); a page opening only
    /// starts one when none ran this hour.
    func refresh(_ journal: JournalModel) async {
        await loadRecords()
        loadLetters(journal)
        buildWeek(journal)
        await runReport(journal)
    }

    /// Runs the engine off the main actor over the whole journal and keeps the result sealed on this phone. Skipped
    /// while a run is under way, or within the hour unless `force`. The kept report answers at once meanwhile.
    func runReport(_ journal: JournalModel, force: Bool = false) async {
        let upkeep = journal.reportUpkeep
        let file = journal.deviceFile("insights-report")
        if report == nil, let kept = file?.read().flatMap(KeptReport.decode) { report = kept }
        guard !upkeep.running else { return }
        if !force, let ran = upkeep.ranAt, journal.clock().timeIntervalSince(ran) < Self.reportEvery { return }
        upkeep.running = true
        defer { upkeep.running = false }
        let input = await wholeInput(journal)
        let made = await Task.detached(priority: .utility) { InsightsEngine.report(input) }.value
        upkeep.ranAt = journal.clock()
        report = made
        if let data = KeptReport.encode(made) { file?.write(data) }
    }
}
