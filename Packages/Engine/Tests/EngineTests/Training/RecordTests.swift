import Foundation
import Store
import Testing

@testable import Engine

@Test func kgLiftedIsLoadTimesRepsOverSetsWithBoth() {
    let sets = Array(repeating: SetLog(step: 0, reps: 15, kg: 20), count: 3) + [SetLog(step: 1, seconds: 30)]
    #expect(kgLifted(sets) == 900)
}

@Test func weeksAreKeptBrokenOrLeftAlone() {
    let days = DayModel(timeZone: TimeZone(identifier: "Europe/London")!)
    func entry(_ day: String, _ miss: MissCost = .full) -> LedgerEntry {
        LedgerEntry(ref: SessionRef(day: day, ordinal: 1), snapshot: nil, closedAtMs: 0, miss: miss)
    }
    var state = CoachState()
    // Two kept weeks, a week with a no-cost miss (neither), a kept week, then a full miss.
    state.ledger = [
        entry("2026-11-02"), entry("2026-11-09"), entry("2026-11-16", .none), entry("2026-11-23"), entry("2026-11-30"),
    ]
    state.closedThrough = "2026-12-06"
    let logs = ["2026-11-02", "2026-11-09", "2026-11-23"].map {
        LogFact(day: DayKey(parsing: $0)!, key: "k", outcome: .done, ref: SessionRef(day: $0, ordinal: 1), minutes: 30)
    }
    let now = days.start(of: DayKey(parsing: "2026-12-07")!).addingTimeInterval(3600)
    let r = recordReport(state: state, logs: logs, now: now, days: days)
    #expect(r.longestStreak == 3 && r.streak == 0)
    #expect(r.owed.map(\.ref.day) == ["2026-11-30"])
    #expect(r.newMedals.map(\.id) == ["first-session", "first-full-week"])
}
