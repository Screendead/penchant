import Foundation
import Store
import Testing

@testable import Actions

// World.now is 2026-12-18 midday in London, so yesterday is the 17th.

private func entry(_ day: String, _ ordinal: Int = 1) -> LedgerEntry {
    LedgerEntry(ref: SessionRef(day: day, ordinal: ordinal), snapshot: nil, closedAtMs: 1_797_000_000_000)
}

/// One session a day from the day after the last closed one through yesterday, as an open closes them.
private let closeToYesterday: @Sendable (CoachState) -> DayClosing.Found? = { s in
    let yesterday = DayKey(parsing: "2026-12-17")!
    var day = s.closedThrough.flatMap { DayKey(parsing: $0) }.map { $0.adding(days: 1) } ?? yesterday
    if day > yesterday { return nil }
    var added: [LedgerEntry] = []
    while day <= yesterday {
        added.append(entry(day.text))
        day = day.adding(days: 1)
    }
    return DayClosing.Found(added: added, closedThrough: yesterday)
}

private let closedOn15 = """
    {"v":6,"rev":3,"closedThrough":"2026-12-15","ledger":[{"ref":"2026-12-15/1","closedAt":1797000000000}]}
    """

@Test func daysCloseOnceIntoTheLedger() async throws {
    let j = FoodJournal(state: closedOn15)
    let runner = ActionRunner(journal: j, sealer: World.sealer)
    #expect(try await runner.closeDays(ctx: World.ctx(), closeToYesterday))
    let copy = try #require(await j.copy)
    #expect(copy.rev == 4 && copy.state.closedThrough == "2026-12-17")
    #expect(copy.state.ledger.map(\.ref.description) == ["2026-12-15/1", "2026-12-16/1", "2026-12-17/1"])

    #expect(try await !runner.closeDays(ctx: World.ctx(), closeToYesterday))
    #expect(await j.writes == 1, "a second open the same day closes nothing")
}

/// Another device closed the same days first: this one reads its state again, finds them closed and writes
/// nothing, so each day has one entry.
@Test func daysAnotherDeviceClosedFirstAreNotClosedTwice() async throws {
    let j = FoodJournal(state: closedOn15)
    await j.beatOnce("""
        {"v":6,"rev":3,"closedThrough":"2026-12-17","ledger":[{"ref":"2026-12-15/1","closedAt":1797000000000},\
        {"ref":"2026-12-16/1","closedAt":1797100000000},{"ref":"2026-12-17/1","closedAt":1797100000000}]}
        """)
    let runner = ActionRunner(journal: j, sealer: World.sealer)
    #expect(try await !runner.closeDays(ctx: World.ctx(), closeToYesterday))
    let copy = try #require(await j.copy)
    #expect(copy.state.ledger.map(\.ref.description) == ["2026-12-15/1", "2026-12-16/1", "2026-12-17/1"])
    #expect(await j.writes == 0)
}

@Test func aStateFromANewerBuildIsNeverClosed() async throws {
    let j = FoodJournal(state: #"{"v":7,"rev":3,"closedThrough":"2026-12-15"}"#)
    let runner = ActionRunner(journal: j, sealer: World.sealer)
    #expect(try await !runner.closeDays(ctx: World.ctx(), closeToYesterday))
    #expect(await j.writes == 0)
}

@Test func noCoachStateMeansNoDaysClose() async throws {
    let j = FoodJournal(state: nil)
    let runner = ActionRunner(journal: j, sealer: World.sealer)
    #expect(try await !runner.closeDays(ctx: World.ctx(), closeToYesterday))
    #expect(await j.writes == 0)
}

/// Whatever the plan hands back, today stays open, a closed day stays as it was, and a ref already in the
/// ledger is not written again.
@Test func closingNeverReachesTodayNorRewritesAClosedDay() async throws {
    let j = FoodJournal(state: closedOn15)
    let runner = ActionRunner(journal: j, sealer: World.sealer)
    let today = DayKey(parsing: "2026-12-18")!
    #expect(try await !runner.closeDays(ctx: World.ctx()) { _ in DayClosing.Found(added: [], closedThrough: today) })
    #expect(
        try await !runner.closeDays(ctx: World.ctx()) { _ in
            DayClosing.Found(added: [entry("2026-12-14")], closedThrough: DayKey(parsing: "2026-12-14")!)
        })
    #expect(await j.writes == 0)

    #expect(
        try await runner.closeDays(ctx: World.ctx()) { _ in
            DayClosing.Found(
                added: [entry("2026-12-14"), entry("2026-12-15"), entry("2026-12-16"), entry("2026-12-16"),
                    entry("2026-12-18")],
                closedThrough: DayKey(parsing: "2026-12-16")!)
        })
    let copy = try #require(await j.copy)
    #expect(copy.state.closedThrough == "2026-12-16")
    #expect(copy.state.ledger.map(\.ref.description) == ["2026-12-15/1", "2026-12-16/1"])
}
