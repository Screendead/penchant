import Engine
import AppIntents
import Foundation
import Kit
import Observation
import Store
import WidgetKit
import Wire

/// Keeps what widgets, controls, Siri's habit list and the Watch read in step with the journal: one snapshot built
/// by one function, written to the App Group and pushed to the Watch whenever it changes. Plaintext, so it holds
/// names, units, totals and the next Need's neutral words, and nothing else.
@MainActor final class SurfaceFeed {
    private let journal: JournalModel
    private let settings: SettingsModel
    private let host: SurfaceHost
    private let watch: any WatchLinking
    private let reload: @MainActor () -> Void
    private let habitNamesChanged: @MainActor () -> Void
    private var running = false
    private var lastPushed: (WatchContext, WatchExtras)?
    private var lastNames: [[String]]?
    /// A log changes several things in a row and a first sync brings thousands: one write follows them all.
    private static let settle = Duration.milliseconds(300)
    /// Writes again at midnight and when a check-in's window opens or closes, which no journal change marks.
    private var boundary: Task<Void, Never>?

    init(
        journal: JournalModel, settings: SettingsModel, host: SurfaceHost = .shared, watch: any WatchLinking,
        reload: @escaping @MainActor () -> Void = { WidgetCenter.shared.reloadAllTimelines() },
        habitNamesChanged: @escaping @MainActor () -> Void = { PenchantShortcuts.updateAppShortcutParameters() }
    ) {
        self.habitNamesChanged = habitNamesChanged
        self.journal = journal
        self.settings = settings
        self.host = host
        self.watch = watch
        self.reload = reload
    }

    func start() {
        guard !running else { return }
        running = true
        track()
    }

    /// Sign-out: nothing of this person stays in the App Group or on the Watch.
    func stop() {
        running = false
        boundary?.cancel()
        boundary = nil
        host.forget()
        reload()
        let watch = watch
        let day = journal.today.text
        Task { await watch.push(.signedOut(day: day), extras: WatchExtras()) }
    }

    private func track() {
        guard running else { return }
        withObservationTracking {
            write()
        } onChange: { [weak self] in
            Task { @MainActor in
                try? await Task.sleep(for: Self.settle)
                self?.track()
            }
        }
    }

    func write() {
        guard running, journal.loaded else { return }
        let snapshot = Self.snapshot(journal)
        let state = Self.state(journal, settings, lastLog: host.lastLog)
        let snapshotChanged = host.files.write(snapshot)
        let stateChanged = host.files.write(state)
        if snapshotChanged || stateChanged { reload() }
        // Siri's "Log {habit}" phrases are built from the snapshot's names. iOS rebuilds them all at each call, so
        // only for a new name.
        let names = snapshot.habits.map { [$0.id, $0.name] }
        if names != lastNames {
            lastNames = names
            habitNamesChanged()
        }
        scheduleBoundary(state.checkIn)
        let context = Self.watchContext(journal, snapshot: snapshot, received: host.receivedFromWatch)
        let extras = WatchExtras(
            caps: [WatchExtras.checkInCap], checkIn: state.checkIn, theme: state.theme)
        if lastPushed.map({ $0.0 != context || $0.1 != extras }) ?? true {
            lastPushed = (context, extras)
            let watch = watch
            Task { await watch.push(context, extras: extras) }
        }
    }

    private func scheduleBoundary(_ due: DueCheckIn?) {
        boundary?.cancel()
        boundary = nil
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = journal.timeZone
        let now = journal.clock()
        let midnight = calendar.nextDate(
            after: now, matching: DateComponents(hour: 0, minute: 0, second: 0), matchingPolicy: .nextTime)
        guard let at = [Self.nextBoundary(due, now: now), midnight].compactMap({ $0 }).min() else { return }
        boundary = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0, at.timeIntervalSince(now)) + 0.5))
            guard !Task.isCancelled else { return }
            self?.write()
        }
    }

    /// The check-in's next edge after `now`: when it is prompted, else when it closes.
    static func nextBoundary(_ due: DueCheckIn?, now: Date) -> Date? {
        guard let due else { return nil }
        let t = now.timeIntervalSince1970
        if due.promptedAt > t { return Date(timeIntervalSince1970: due.promptedAt) }
        if due.closesAt > t { return Date(timeIntervalSince1970: due.closesAt) }
        return nil
    }

    static func snapshot(_ journal: JournalModel) -> WidgetSnapshot {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = journal.timeZone
        let habits = journal.habits.map { habit in
            WidgetSnapshot.Source(
                id: habit.id, name: habit.name, unitOne: habit.unitLabel.map { habit.unitSingular ?? $0 } ?? habit.unit.rawValue,
                unitOther: habit.unitLabel ?? habit.unit.rawValue + "s", createdAt: habit.createdAt.date,
                archived: habit.archived, locked: habit.locked)
        }
        let now = journal.clock()
        let since = calendar.date(byAdding: .day, value: -WidgetSnapshot.topWindowDays, to: now) ?? .distantPast
        let entries = journal.entries.reversed().prefix { $0.createdAt.date >= since }.map {
            WidgetSnapshot.Entry(viceID: $0.viceID, measure: journal.amount(of: $0), at: $0.createdAt.date)
        }
        return WidgetSnapshot.build(
            uid: journal.uid, habits: habits, entries: entries, today: now, calendar: calendar)
    }

    static func state(_ journal: JournalModel, _ settings: SettingsModel, lastLog: LastLog?) -> SurfaceState {
        let list = journal.walkThrough
        let next = list.first.map {
            NextNeed(
                kind: $0.kind.rawValue, words: $0.lockScreenWords, more: Int32(max(0, list.count - 1) + journal.needs.more),
                subject: $0.id.subject, day: $0.id.day.text,
                tap: $0.kind == .todaysSession ? "session.logWithoutPlayer" : nil)
        }
        // weekStreak and owed stay nil (no plan) until the journal reads coachState's ledger.
        return SurfaceState(
            theme: settings.theme.id, next: next,
            checkIn: CheckInAnswers.due(journal: journal, settings: settings), lastLog: lastLog)
    }

    /// The Watch's rows: the snapshot's top habits in its order, with today's totals.
    static func watchContext(_ journal: JournalModel, snapshot: WidgetSnapshot, received: [String]) -> WatchContext {
        let byID = Dictionary(snapshot.habits.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let rows = snapshot.top.compactMap { byID[$0] }.map {
            WatchContext.Habit(
                id: $0.id, name: $0.name, unitOne: $0.unitOne, unitOther: $0.unitOther, slot: $0.slot,
                style: $0.style.rawValue, today: $0.week.last ?? 0)
        }
        return WatchContext(uid: journal.uid, day: journal.today.text, habits: rows, received: received)
    }
}
