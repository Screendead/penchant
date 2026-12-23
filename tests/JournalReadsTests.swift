import Actions
import Engine
import Observation
import Store
import XCTest

@testable import Penchant

/// The journal holds what it works out, so a missed input would leave a screen quietly wrong. Each test changes one
/// input and asks both that a reader is told and that the next read is right.
@MainActor final class JournalReadsTests: XCTestCase {
    private let start = PreviewJournal.now

    func testLoggingAndUndoMoveTheCountTheDialAndTheLine() async throws {
        let journal = await PreviewJournal.model()
        let coffee = try XCTUnwrap(journal.habits.first { $0.name == "Coffee" })
        let day = journal.today
        XCTAssertEqual(journal.count(of: coffee.id, on: day), 2)
        let beads = journal.beads(on: day).count
        let count = Watch { _ = journal.count(of: coffee.id, on: day) }
        let dial = Watch { _ = journal.beads(on: day) }
        let line = Watch { _ = journal.dayLine }

        let receipt = await journal.logOne(coffee)
        await until { journal.entries(on: day, habitID: coffee.id).count == 3 }
        XCTAssertTrue(count.told && dial.told && line.told)
        XCTAssertEqual(journal.count(of: coffee.id, on: day), 3)
        XCTAssertEqual(journal.beads(on: day).count, beads + 1)
        XCTAssertNotNil(journal.entry(try XCTUnwrap(receipt?.refs.first?.id)))

        await journal.takeBack()
        await until { journal.count(of: coffee.id, on: day) == 2 }
        XCTAssertEqual(journal.count(of: coffee.id, on: day), 2)
        XCTAssertEqual(journal.beads(on: day).count, beads)
    }

    func testOneCollectionNeverRedrawsAnothersReaders() async throws {
        let journal = await PreviewJournal.model(.fullDay)
        let habit = journal.habits[0]
        // The launch's own writes to the app state land first.
        await until { journal.appState.areas != nil && journal.appState.intakeCopied }
        let mood = Watch { _ = (journal.moods, journal.records[.moods]) }
        let food = Watch { _ = (journal.meals, journal.chosen, journal.appState) }
        let urges = journal.urges.count
        await journal.run(UrgeLog.self, .init(habitId: habit.id, level: 3, at: start))
        await until { journal.urges.count == urges + 1 }
        await journal.logOne(habit)
        await until { journal.count(of: habit.id, on: journal.today) > 2 }
        XCTAssertFalse(mood.told)
        XCTAssertFalse(food.told)

        let entries = Watch { _ = (journal.entries, journal.beads(on: journal.today)) }
        await journal.run(MoodNew.self, .init(family: "joy", word: "content", strength: 3, at: start.addingTimeInterval(-60)))
        await until { journal.moods.count == 2 }
        XCTAssertTrue(mood.told)
        XCTAssertFalse(entries.told)
    }

    func testTheNeedsFollowEveryInputOutsideTheJournal() async throws {
        let journal = await PreviewJournal.model(.needsDue)
        func kinds() -> [NeedKind] { journal.needs.needs.map(\.kind) }
        func moves(_ what: String, _ change: () -> Void, _ check: () -> Bool) {
            let watch = Watch { _ = journal.walkThrough }
            change()
            XCTAssertTrue(watch.told, "\(what) told nobody")
            XCTAssertTrue(check(), "\(what) left the Needs as they were")
        }
        XCTAssertTrue(kinds().contains(.checkIn))
        moves("an account fact", { journal.account.emailVerified = true; journal.account.refusedWrites = 1; journal.account.oldestRefusedAt = start }) {
            kinds().contains(.refusedChanges)
        }
        moves("an accepted follow-up", { journal.urgeFollowUps = [] }) { !kinds().contains(.stillThere) }
        moves("a check-in fact", { journal.checkInFacts = nil }) { !kinds().contains(.checkIn) }
        let gaps = try XCTUnwrap(journal.needs.needs.first { $0.kind == .yesterdaysGaps })
        moves("putting one away", { journal.putAway(gaps, until: nil) }) { !kinds().contains(.yesterdaysGaps) }
        moves("the weigh-in day", { journal.weighInWeekday = journal.today.weekdayIndex }) { kinds().contains(.weighIn) }
        let patterns = PatternsModel()
        moves("the patterns model arriving", { journal.patterns = patterns }) { true }
        let outputs = Watch { _ = journal.modelOutputs }
        patterns.lastWeekBuilt = journal.today.monday
        XCTAssertTrue(outputs.told)
    }

    func testTheClockMovesTheNeedsTheDayAndTheDayShown() async throws {
        let clock = Hands(start)
        var source: PreviewSource?
        let seeded = await PreviewJournal.model(.needsDue) { source = $0; return $0 }
        let journal = JournalModel(
            source: try XCTUnwrap(source), clock: { clock.now }, timeZone: PreviewJournal.timeZone, locale: PreviewJournal.locale)
        defer { journal.close(); seeded.close() }
        await journal.firstLoad()
        await journal.recordsLoaded()
        func has(_ kind: NeedKind) -> Bool { journal.needs.needs.contains { $0.kind == kind } }

        // Opens 20 s into a minute: right on the next read, with no tick.
        journal.checkInFacts = CheckInFacts(moments: [CheckInMoment(id: "p", at: start.addingTimeInterval(20))])
        XCTAssertFalse(has(.checkIn))
        clock.now = start.addingTimeInterval(21)
        XCTAssertTrue(has(.checkIn))

        clock.now = start.addingTimeInterval(20 + 3600)
        let card = Watch { _ = journal.walkThrough }
        journal.tick()
        XCTAssertTrue(card.told)
        XCTAssertFalse(has(.checkIn))

        let today = journal.today
        let header = Watch { _ = journal.today }
        let minute = Watch { _ = journal.beads(on: journal.day) }
        clock.now = clock.now.addingTimeInterval(60)
        journal.tick()
        XCTAssertFalse(header.told, "a minute is not a day")
        XCTAssertFalse(minute.told)
        clock.now = journal.days.start(of: today.adding(days: 1)).addingTimeInterval(1)
        XCTAssertEqual(journal.today, today.adding(days: 1), "right before any tick")
        journal.tick()
        XCTAssertTrue(header.told)
        XCTAssertEqual(journal.day, today.adding(days: 1))

        journal.day = today.adding(days: -3)
        clock.now = clock.now.addingTimeInterval(86400)
        journal.tick()
        XCTAssertEqual(journal.day, today.adding(days: -3), "a past day being read stays")
    }

    func testRewritingTheHealthFileMovesReadiness() async throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let journal = await PreviewJournal.model(.switchBuild) { inner in
            var inner = inner
            inner.deviceFiles = dir
            return inner
        }
        defer { journal.close() }
        let before = journal.readiness
        func file(tonight: Double) -> HealthDaily {
            var health = HealthDaily()
            for back in 0..<60 {
                health.days[journal.today.adding(days: -back).text] = [
                    "heartRateVariabilitySDNN": back == 0 ? tonight : 60 + Double(back % 3), "restingHeartRate": back == 0 ? 75 : 52,
                    "sleepAsleep": back == 0 ? 200 : 460,
                ]
            }
            return health
        }
        let watch = Watch { _ = journal.scheduled(count: 1) }
        journal.healthFiles.daily?.write(file(tonight: 20))
        await until { watch.told }
        XCTAssertTrue(watch.told)
        XCTAssertNotEqual(journal.readiness, before)
        let poor = journal.readiness
        journal.healthFiles.daily?.write(HealthDaily())
        await until { journal.readiness != poor }
        XCTAssertEqual(journal.readiness, before)
    }

    func testAReadTheServerKeepsRefusingIsToldAndRecovers() async throws {
        let server = Server()
        let journal = await PreviewJournal.model(.longHistory) { ServedSource(inner: $0, server: server) }
        defer { journal.close() }
        journal.troubleAfter = .milliseconds(80)
        XCTAssertNil(journal.readTrouble)
        let held = journal.entries

        server.window.yield(Snapshot(rows: [], fromCache: true, fault: 9))
        await until { !journal.readFaults.isEmpty }
        XCTAssertNil(journal.readTrouble, "the first refusal says nothing")
        let banner = Watch { _ = journal.readTrouble }
        await until { journal.readTrouble != nil }
        XCTAssertTrue(banner.told)
        XCTAssertEqual(journal.readTrouble, "Can't reach your entries. Trying again.")
        XCTAssertFalse(journal.offline)
        XCTAssertEqual(journal.entries, held, "what was shown stays")

        server.window.yield(Snapshot(rows: held))
        await until { journal.readTrouble == nil }
        XCTAssertNil(journal.readTrouble)
        XCTAssertTrue(journal.readFaults.isEmpty)
    }

    func testASlowWholeReadAnswersFromTheCacheAndTheServersRowsReplaceIt() async throws {
        let server = Server()
        let journal = await PreviewJournal.model(.longHistory) { ServedSource(inner: $0, server: server) }
        defer { journal.close() }
        journal.wholeReadPatience = .milliseconds(100)
        let old = Entry(
            id: "old", document: StoredDocument(id: "old", data: [("createdAt", .timestamp(seconds: 1_700_000_000, nanoseconds: 0))]),
            opened: nil)
        server.older.yield(Snapshot(rows: [old], fromCache: true))

        // The listen stays open, so only the limit can end the wait.
        let slow = await journal.wholeEntries()
        XCTAssertFalse(slow.confirmed)
        XCTAssertEqual(slow.rows.first?.id, "old")

        let revision = journal.wholeRevision
        var older = old
        older.id = "older"
        server.older.yield(Snapshot(rows: [], fromCache: true, fault: 9))
        server.older.yield(Snapshot(rows: [older, old]))
        await until { journal.wholeRevision > revision }
        let landed = await journal.wholeEntries()
        XCTAssertTrue(landed.confirmed)
        XCTAssertEqual(landed.rows.prefix(2).map(\.id), ["older", "old"])
        XCTAssertTrue(journal.readFaults.isEmpty)
    }

    func testALimitReturnsWhileTheLoserRunsOn() async {
        let never = Task { while !Task.isCancelled { try? await Task.sleep(for: .seconds(60)) } }
        defer { never.cancel() }
        let took = await ContinuousClock().measure {
            let answer = await firstWithin(.milliseconds(100), never)
            XCTAssertNil(answer)
        }
        XCTAssertLessThan(took, .seconds(5))
    }

    private func until(_ done: () -> Bool) async {
        for _ in 0..<400 where !done() { try? await Task.sleep(for: .milliseconds(10)) }
    }
}

/// Whether what `read` read has changed since, as a view would be told.
@MainActor private final class Watch {
    private(set) var told = false

    init(_ read: () -> Void) {
        withObservationTracking(read) { [weak self] in MainActor.assumeIsolated { self?.told = true } }
    }
}

private final class Hands: @unchecked Sendable {
    var now: Date
    init(_ now: Date) { self.now = now }
}

private final class Server: Sendable {
    let window: AsyncStream<Snapshot<Entry>>.Continuation
    let windowStream: AsyncStream<Snapshot<Entry>>
    let older: AsyncStream<Snapshot<Entry>>.Continuation
    let olderStream: AsyncStream<Snapshot<Entry>>

    init() {
        (windowStream, window) = AsyncStream.makeStream()
        (olderStream, older) = AsyncStream.makeStream()
    }
}

/// The preview journal whose entry listens also say whatever the test makes the server say.
private struct ServedSource: JournalSource {
    let inner: PreviewSource
    let server: Server

    var uid: String { inner.uid }
    var journal: any Journal { inner.journal }
    var sealer: Sealer { inner.sealer }
    func habits() -> AsyncStream<Snapshot<Habit>> { inner.habits() }
    func records(_ collection: StoreCollection, from: Date) -> AsyncStream<Snapshot<SealedRecord>> {
        inner.records(collection, from: from)
    }
    func habitEntries(habitID: String, through: Timestamp?, limit: Int) async -> Snapshot<Entry> { Snapshot(rows: []) }
    func refusedChanges() -> AsyncStream<[RefusedChange]> { inner.refusedChanges() }
    func dismiss(_ change: RefusedChange) async {}
    func recoveryKey() -> AsyncStream<RecoveryKeyFacts> { inner.recoveryKey() }
    func markRecoveryKeySaved() async -> Bool { true }

    func entries(from: Date, to: Date) -> AsyncStream<Snapshot<Entry>> {
        guard to == .distantFuture else { return server.olderStream }
        let rows = inner.entries(from: from, to: to)
        // Once: a write of the journal's own at launch would otherwise answer for the server.
        Task { [server] in for await snapshot in rows { return _ = server.window.yield(snapshot) } }
        return server.windowStream
    }
}
