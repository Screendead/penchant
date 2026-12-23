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

    /// One change reaches a follower twice, itself and through what is worked out from it. Runs that doubled with each
    /// log once took every system handle the app may hold, and iOS ended it.
    func testAFollowerRunsOnceForEachChange() async throws {
        let journal = await PreviewJournal.model()
        let coffee = try XCTUnwrap(journal.habits.first { $0.name == "Coffee" })
        let day = journal.today
        let before = journal.count(of: coffee.id, on: day)
        var runs = 0
        follow {
            _ = (journal.entries, journal.dayLine, journal.beads(on: day), journal.count(of: coffee.id, on: day), journal.needs)
            runs += 1
            return runs < 5000
        }
        for n in 1...8 {
            await journal.logOne(coffee)
            await until { journal.count(of: coffee.id, on: day) == before + Double(n) }
        }
        XCTAssertGreaterThan(runs, 8)
        XCTAssertLessThan(runs, 80)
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

    /// The Training strip and Progress read one record: a session kept before the window has its log, and one an outside
    /// workout was counted for is not owed.
    func testTheLedgerReadsLogsFromBeforeTheWindowAndCountedWorkouts() async throws {
        let journal = await PreviewJournal.model(.switchBuild) { LedgerSource(inner: $0) }
        defer { journal.close() }
        func ref(_ back: Int) -> SessionRef { SessionRef(day: journal.today.adding(days: -back).text, ordinal: 1) }
        await until { journal.logsBeforeWindow != nil }
        let status = journal.ledgerStatus
        XCTAssertEqual(status[ref(LedgerSource.old)], .kept)
        XCTAssertEqual(status[ref(LedgerSource.counted)], .kept)
        XCTAssertEqual(status[ref(LedgerSource.owed)], .owed)
        let record = journal.record(await journal.everySessionLog())
        XCTAssertEqual(record.owed.map(\.ref), [ref(LedgerSource.owed)])
    }

    /// The meal guide's aim and the weigh-in's starting weight go by the last one, however old.
    func testAWeighInFromBeforeTheWindowIsStillTheLast() async throws {
        let journal = await PreviewJournal.model(.switchBuild) { LedgerSource(inner: $0) }
        defer { journal.close() }
        await until { !journal.weighIns.isEmpty }
        XCTAssertEqual(journal.records[.weighIns]?.count, 0)
        XCTAssertEqual(journal.weighIns.map(\.weighIn.kg), [81.5])
    }

    /// The files' protection cannot be tried on the Simulator; what stands between them and a journal opened behind the
    /// lock can.
    func testAFileTheLockKeptIsNotWrittenOverUntilItIsRead() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = SealedDeviceFile(directory: dir, uid: "u", name: .needState, sealer: try Sealer(key: Data(repeating: 7, count: 32)))
        file.write(Data("kept".utf8))
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file.url.path)
        XCTAssertTrue(file.heldByLock)
        XCTAssertNil(file.read())
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.url.path)
        file.write(Data("empty".utf8))
        XCTAssertEqual(file.read(), Data("kept".utf8))
        file.write(Data("next".utf8))
        XCTAssertEqual(file.read(), Data("next".utf8))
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

/// The preview journal with a ledger reaching back past the window, the one log that closes its oldest session, and an
/// outside workout counted as another.
private struct LedgerSource: JournalSource {
    static let old = 80, counted = 5, owed = 3
    let inner: PreviewSource

    var uid: String { inner.uid }
    var journal: any Journal { inner.journal }
    var sealer: Sealer { inner.sealer }
    func habits() -> AsyncStream<Snapshot<Habit>> { inner.habits() }
    func entries(from: Date, to: Date) -> AsyncStream<Snapshot<Entry>> { inner.entries(from: from, to: to) }
    func habitEntries(habitID: String, through: Timestamp?, limit: Int) async -> Snapshot<Entry> { Snapshot(rows: []) }
    func refusedChanges() -> AsyncStream<[RefusedChange]> { inner.refusedChanges() }
    func dismiss(_ change: RefusedChange) async {}
    func recoveryKey() -> AsyncStream<RecoveryKeyFacts> { inner.recoveryKey() }
    func markRecoveryKeySaved() async -> Bool { true }

    private func day(_ back: Int) -> String { PreviewJournal.today.adding(days: -back).text }

    func records(_ c: StoreCollection, from: Date) -> AsyncStream<Snapshot<SealedRecord>> {
        func record(_ id: String, _ back: Int, _ content: JSONObject) -> SealedRecord {
            let at = PreviewJournal.now.addingTimeInterval(-Double(back) * 86400)
            let context = SealContext.document(c.rawValue, id)
            let sealed =
                c.fileEnvelope ? sealer.sealFile(JSON.encode(content), context: context) : try! sealer.sealFields(content, context: context)
            return SealedRecord(
                c,
                document: StoredDocument(
                    id: id,
                    data: [("createdAt", .timestamp(seconds: Int64(at.timeIntervalSince1970), nanoseconds: 0)), ("sealed", .bytes(sealed))]),
                sealer: sealer)
        }
        let rows: [SealedRecord]
        switch c {
        case .coachState:
            var state = CoachState()
            state.ledger = [Self.old, Self.counted, Self.owed].map {
                LedgerEntry(ref: SessionRef(day: day($0), ordinal: 1), snapshot: nil, closedAtMs: 0)
            }
            var workout = JSONObject([
                "id": .string("w1"), "activity": .string("run"), "minutes": .int(30), "credit": .string("counts"),
                "creditRef": .string("\(day(Self.counted))/1"),
            ])
            workout["start"] = .int(Int64(PreviewJournal.now.timeIntervalSince1970 - Double(Self.counted) * 86400) * 1000)
            var json = state.json
            json["workouts"] = .array([.object(workout)])
            rows = [record(uid, 100, json)]
        case .trainingSessions:
            rows = [
                record(
                    "log", Self.old,
                    JSONObject([
                        "sessionKey": .string("easy"), "plannedFor": .string(day(Self.old)), "outcome": .string("done"),
                        "ref": .string("\(day(Self.old))/1"),
                    ]))
            ]
        case .weighIns:
            rows = [record("scale", Self.old, JSONObject(["v": .int(1), "kg": .double(81.5), "at": .int(1_790_000_000_000)]))]
        default: return inner.records(c, from: from)
        }
        return AsyncStream { $0.yield(Snapshot(rows: rows.filter { $0.createdAt.date >= from })) }
    }
}
