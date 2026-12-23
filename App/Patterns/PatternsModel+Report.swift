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
    /// How soon opening Patterns runs it again. Elsewhere once a day is enough: a run reads the whole journal.
    nonisolated static let reportEvery: TimeInterval = 3600
    /// Calendar busy times are read back this far each run, and never stored.
    static let calendarDays = 180

    /// The window the journal holds, for what a page computes in passing (a marked date's four weeks) and renders.
    func input(_ journal: JournalModel) -> InsightsInput {
        let days = JournalDays(
            dayModel: journal.days, habits: journal.habits.map(HabitInfo.init(habit:)),
            uses: journal.entries.map(HabitUse.init(entry:)))
        let held = journal.records
        var input = InsightsInput(
            today: journal.today, journal: days, habitNames: Self.names(journal))
        input.cleanDays = ReportInputs.cleanDays(held[.dayStates] ?? [])
        input.moods = ReportInputs.moods(held[.moods] ?? [], days: journal.days)
        input.meals = ReportInputs.meals(journal.meals.map(\.meal), days: journal.days)
        input.weights = ReportInputs.weights(held[.weighIns] ?? [])
        return input
    }

    static func names(_ journal: JournalModel) -> [String: String] {
        Dictionary(journal.habits.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
    }

    /// The whole journal, as the engine reads it: every entry and record from the journal's floor, and the calendar's
    /// busy times while it is connected.
    func wholeInput(_ journal: JournalModel) async -> InsightsInput {
        let entries = await journal.allEntries()
        let logs = await journal.allRecords(.trainingSessions).compactMap(\.sessionLog)
        let moodRecords = await journal.allRecords(.moods)
        let meals = await journal.allRecords(.meals).compactMap { r in r.opened.flatMap { Meal.read(.object($0)) } }
        let days = JournalDays(
            dayModel: journal.days, habits: journal.habits.map(HabitInfo.init(habit:)), uses: entries.map(HabitUse.init(entry:)))
        var calendar: [CalendarDay]?
        if calendarAccess == .allowed {
            let today = journal.today
            let read = await self.calendar.days(today.adding(days: 1 - Self.calendarDays)...today, in: journal.timeZone)
            // An empty read is a calendar that gave nothing, not one with no busy time.
            calendar = read.isEmpty ? nil : read
        }
        let sessions: [SessionMoment] = logs.compactMap { log in
            guard let day = DayKey(parsing: log.plannedFor) else { return nil }
            let state: SessionMoment.State = switch log.outcome {
            case .skipped: .skipped
            case .partial: .partial
            default: .done
            }
            let at = (log.startedAtMs ?? log.loggedAtMs).map { Date(timeIntervalSince1970: Double($0) / 1000) }
            return SessionMoment(day: day, state: state, at: at, effort: log.effort)
        }
        var input = InsightsInput(
            today: journal.today, journal: days, sessions: sessions, calendar: calendar, habitNames: Self.names(journal))
        input.cleanDays = ReportInputs.cleanDays(await journal.allRecords(.dayStates))
        input.moods = ReportInputs.moods(moodRecords, days: journal.days)
        input.meals = ReportInputs.meals(meals, days: journal.days)
        input.weights = ReportInputs.weights(await journal.allRecords(.weighIns))
        input.urges = WeekReads.urges(await journal.allRecords(.urges).compactMap(\.urge))
        input.checkIns = ReportInputs.checkIns(await journal.allRecords(.checkIns))
        input.health = ReportInputs.health(journal.readHealth())
        input.alcoholHabits = Set(journal.habits.filter { $0.category == .alcohol }.map(\.id))
        input.caffeineHabits = Set(journal.habits.filter { $0.category == .caffeine }.map(\.id))
        return input
    }

    /// Reads the records the pages show, and runs the report when the kept one is from another day; `fresh`, for the
    /// page that is the report, when none ran this hour.
    func refresh(_ journal: JournalModel, fresh: Bool = false) async {
        await loadRecords()
        loadLetters(journal)
        buildWeek(journal)
        await runReport(journal, fresh: fresh)
    }

    /// Runs the engine off the main actor over the whole journal and keeps the result sealed on this phone. Skipped
    /// while a run is under way, within the hour, or on the day of the kept one unless `fresh`; `force` runs it anyway.
    /// The kept report answers at once meanwhile.
    func runReport(_ journal: JournalModel, fresh: Bool = false, force: Bool = false) async {
        let upkeep = journal.reportUpkeep
        let file = journal.deviceFile(.insightsReport)
        if report == nil, let kept = file?.read().flatMap(KeptReport.decode) { report = kept }
        guard !upkeep.running else { return }
        if !force, Self.waitUntil(ranAt: upkeep.ranAt, now: journal.clock()) != nil { return }
        if !force, !fresh, report?.asOf == journal.today { return }
        upkeep.running = true
        defer { upkeep.running = false }
        let input = await wholeInput(journal)
        let made = await Task.detached(priority: .utility) { InsightsEngine.report(input) }.value
        upkeep.ranAt = journal.clock()
        report = made
        if let data = KeptReport.encode(made) { file?.write(data) }
    }

    /// Nil when a run may start now; otherwise when the hour since the last run is up.
    nonisolated static func waitUntil(ranAt: Date?, now: Date) -> Date? {
        guard let ranAt else { return nil }
        let next = ranAt.addingTimeInterval(reportEvery)
        return now < next ? next : nil
    }
}
