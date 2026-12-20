import Engine
import Foundation
import Store

/// When the report last ran for this journal, and whether a run is under way. One per opened journal, so a second
/// account never inherits the first one's clock.
@MainActor final class ReportUpkeep {
    var ranAt: Date?
    var running = false
    /// What the last run read from Health, so a Health refresh that changed nothing runs nothing.
    var health: HealthDaily?
    var healthStamp: Date?
    /// The one run waiting for the hour to pass after Health changed.
    var waiting: Task<Void, Never>?
    var watching = false
    /// Findings whose card has been shown while new; read from the sealed file on first use.
    var seen: Set<String>?
}

/// The kept report: what the engine reads and when it runs.
extension PatternsModel {
    /// A run at most this often while the app is in use; launch after a sync always runs.
    nonisolated static let reportEvery: TimeInterval = 3600
    /// Calendar busy times are read back this far each run, and never stored.
    static let calendarDays = 180
    /// How often the Health file is checked for a change.
    static let healthCheckEvery: Duration = .seconds(120)

    /// The window the journal holds, for what a page computes in passing (a marked date's four weeks) and renders.
    func input(_ journal: JournalModel) -> InsightsInput {
        let days = JournalDays(
            dayModel: journal.days, habits: journal.habits.map(HabitInfo.init(habit:)),
            uses: journal.entries.map(HabitUse.init(entry:)))
        let held = journal.records
        var input = InsightsInput(
            today: journal.today, journal: days, markers: markers, previous: report, habitNames: Self.names(journal))
        input.cleanDays = ReportInputs.cleanDays(held[.dayStates] ?? [])
        input.moods = ReportInputs.moods(held[.moods] ?? [], days: journal.days)
        input.meals = ReportInputs.meals(journal.meals.map(\.meal), days: journal.days)
        input.weights = ReportInputs.weights(held[.weighIns] ?? [])
        return input
    }

    static func names(_ journal: JournalModel) -> [String: String] {
        Dictionary(journal.habits.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
    }

    /// The whole journal, as the engine reads it: every entry and record from the journal's floor, Health's days
    /// and the calendar's busy times while each is connected.
    func wholeInput(_ journal: JournalModel, health: HealthDaily?) async -> InsightsInput {
        let entries = await journal.allEntries()
        let urges = await journal.allRecords(.urges).compactMap(\.urge)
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
            return SessionMoment(day: day, state: state, effort: log.effort.map(Double.init))
        }
        var input = InsightsInput(
            today: journal.today, journal: days, urges: moments, sessions: sessions, calendar: calendar, markers: markers,
            previous: report, seen: seen(journal), habitNames: Self.names(journal))
        input.cleanDays = ReportInputs.cleanDays(await journal.allRecords(.dayStates))
        input.moods = ReportInputs.moods(moodRecords, days: journal.days)
        input.prompts = ReportInputs.prompts(moods: moodRecords, checkIns: await journal.allRecords(.checkIns))
        input.meals = ReportInputs.meals(meals, days: journal.days)
        input.weights = ReportInputs.weights(await journal.allRecords(.weighIns))
        input.health = ReportInputs.health(health)
        input.screen = ReportInputs.screen(await journal.allRecords(.screenDays))
        input.planChanges = ReportInputs.planChanges(journal.coachState, days: journal.days)
        return input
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
        watchHealth(journal)
        guard !upkeep.running else { return }
        if !force, Self.waitUntil(ranAt: upkeep.ranAt, now: journal.clock()) != nil { return }
        upkeep.running = true
        defer { upkeep.running = false }
        let healthFile = journal.healthFiles.daily
        let stamp = healthFile.flatMap { Self.stamp($0) }
        let health = healthFile?.read(HealthDaily.self)
        let input = await wholeInput(journal, health: health)
        let ran = await Task.detached(priority: .utility) { InsightsEngine.report(input) }.value
        // A card shown while the run was under way.
        let made = Self.marking(ran, seen: seen(journal))
        upkeep.ranAt = journal.clock()
        upkeep.health = health
        upkeep.healthStamp = stamp
        upkeep.waiting?.cancel()
        upkeep.waiting = nil
        report = made
        if let data = KeptReport.encode(made) { file?.write(data) }
        keepSeen(made, journal)
    }

    /// Nil when a run may start now; otherwise when the hour since the last run is up.
    nonisolated static func waitUntil(ranAt: Date?, now: Date) -> Date? {
        guard let ranAt else { return nil }
        let next = ranAt.addingTimeInterval(reportEvery)
        return now < next ? next : nil
    }

    nonisolated static func stamp(_ file: SealedDeviceFile) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: file.url.path))?[.modificationDate] as? Date
    }

    // MARK: Health

    /// Checks the Health file every few minutes while this journal is open.
    private func watchHealth(_ journal: JournalModel) {
        let upkeep = journal.reportUpkeep
        guard !upkeep.watching, journal.healthFiles.daily != nil else { return }
        upkeep.watching = true
        Task { [weak self, weak journal] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.healthCheckEvery)
                guard let self, let journal, journal.reportUpkeep === upkeep else { return }
                await self.healthChanged(journal)
            }
        }
    }

    /// After Health's file changes: when what the report reads from it differs, the report runs again, now if the
    /// hour since the last run is up, else once when it is.
    func healthChanged(_ journal: JournalModel) async {
        let upkeep = journal.reportUpkeep
        guard upkeep.ranAt != nil, let file = journal.healthFiles.daily else { return }
        let stamp = Self.stamp(file)
        guard stamp != upkeep.healthStamp else { return }
        let health = file.read(HealthDaily.self)
        guard ReportInputs.health(health) != ReportInputs.health(upkeep.health) else {
            upkeep.healthStamp = stamp
            return
        }
        guard let next = Self.waitUntil(ranAt: upkeep.ranAt, now: journal.clock()) else {
            await runReport(journal)
            return
        }
        guard upkeep.waiting == nil else { return }
        let wait = max(0, next.timeIntervalSince(journal.clock()))
        upkeep.waiting = Task { [weak self, weak journal] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled, let self, let journal, journal.reportUpkeep === upkeep else { return }
            upkeep.waiting = nil
            await self.runReport(journal)
        }
    }

    // MARK: Seen

    /// The findings whose card has been shown while new, kept sealed on this phone.
    func seen(_ journal: JournalModel) -> Set<String> {
        let upkeep = journal.reportUpkeep
        if let held = upkeep.seen { return held }
        let read = journal.deviceFile("patterns-seen")?.read([String].self).map(Set.init) ?? []
        upkeep.seen = read
        return read
    }

    /// A new finding's card was shown: it is new no longer, here and in the kept report.
    func shown(_ pattern: Pattern, _ journal: JournalModel) {
        guard pattern.isNew else { return }
        var held = seen(journal)
        guard held.insert(pattern.id).inserted else { return }
        journal.reportUpkeep.seen = held
        journal.deviceFile("patterns-seen")?.write(held.sorted())
        guard let report else { return }
        let next = Self.marking(report, seen: held)
        self.report = next
        if let data = KeptReport.encode(next) { journal.deviceFile("insights-report")?.write(data) }
    }

    /// The report with every seen finding no longer new.
    nonisolated static func marking(_ report: InsightsReport, seen: Set<String>) -> InsightsReport {
        guard report.patterns.contains(where: { $0.isNew && seen.contains($0.id) }) else { return report }
        let patterns = report.patterns.map { p in
            p.isNew && seen.contains(p.id) ? Pattern(id: p.id, link: p.link, isNew: false) : p
        }
        return InsightsReport(
            asOf: report.asOf, patterns: patterns, notClear: report.notClear, descriptions: report.descriptions,
            changes: report.changes, unavailable: report.unavailable, modelDays: report.modelDays)
    }

    /// Keeps only ids a finding still new in this run needs. Once a run has made a seen finding old, the kept
    /// report says so and its id goes.
    private func keepSeen(_ made: InsightsReport, _ journal: JournalModel) {
        let held = seen(journal)
        let kept = held.intersection(made.patterns.filter(\.isNew).map(\.id))
        guard kept != held else { return }
        journal.reportUpkeep.seen = kept
        journal.deviceFile("patterns-seen")?.write(kept.sorted())
    }
}
