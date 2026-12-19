import Foundation
import Store
import Testing

@testable import Actions

private let held = """
    {"v":6,"rev":3,"runsPlan":true,"longestStreak":5,"bestLevel":7,"medals":[{"id":"first-session","at":1793655600000}]}
    """

private func found(_ ids: [String], streak: Int64) -> @Sendable (CoachState) -> RecordKeeping.Found {
    { _ in RecordKeeping.Found(earned: ids.map { .init(id: $0, atMs: 1_796_000_000_000) }, longestStreak: streak) }
}

/// Two devices earn the same medal at one open: the one whose write lands second reads the first's state again,
/// adds nothing and reports nothing to announce.
@Test func aMedalAnotherDeviceStoredFirstIsNeitherAddedNorAnnounced() async throws {
    let j = FoodJournal(state: held)
    await j.beatOnce("""
        {"v":6,"rev":3,"longestStreak":5,"bestLevel":7,"medals":[{"id":"first-session","at":1793655600000},\
        {"id":"sessions-10","at":1795000000000}]}
        """)
    let runner = ActionRunner(journal: j, sealer: World.sealer)
    let added = try await runner.keepRecord(ctx: World.ctx(), found(["first-session", "sessions-10"], streak: 5))
    #expect(added.isEmpty)
    #expect(try #require(await j.copy).state.medals.map(\.id) == ["first-session", "sessions-10"])
}

@Test func newMedalsAndALongerRunAreStoredOnceAndTheFrozenLevelKept() async throws {
    let j = FoodJournal(state: held)
    let runner = ActionRunner(journal: j, sealer: World.sealer)
    let added = try await runner.keepRecord(ctx: World.ctx(), found(["first-session", "streak-4", "bogus"], streak: 6))
    #expect(added.map(\.id) == ["streak-4"])
    let copy = try #require(await j.copy)
    #expect(copy.rev == 4 && copy.state.medals.map(\.id) == ["first-session", "streak-4"])
    #expect(copy.state.longestStreak == 6 && copy.state.bestLevel == 7)

    #expect(try await runner.keepRecord(ctx: World.ctx(), found(["streak-4"], streak: 2)).isEmpty)
    #expect(await j.writes == 1, "nothing new, and a shorter run never lowers the longest: no write")
}

@Test func noCoachStateMeansNothingIsWritten() async throws {
    let j = FoodJournal(state: nil)
    let runner = ActionRunner(journal: j, sealer: World.sealer)
    #expect(try await runner.keepRecord(ctx: World.ctx(), found(["first-session"], streak: 1)).isEmpty)
    #expect(await j.writes == 0)
}
