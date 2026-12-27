import Actions
import Engine
import Store
import XCTest

@testable import Penchant

@MainActor final class SpineTests: XCTestCase {
    func testTheWindowReachesTheSameWeekdayEightWeeksBack() async {
        let journal = await PreviewJournal.model()
        XCTAssertGreaterThanOrEqual(JournalModel.windowDays, 57)
        XCTAssertFalse(journal.entries(on: journal.today.adding(days: -56)).isEmpty)
        XCTAssertEqual(journal.dayLine, "3 vapes. Usually 4 by now.")
    }

    func testWritesReachTheWholeJournalReadsBeforeTheWindow() async throws {
        let journal = await PreviewJournal.model(.longHistory)
        let windowStart = journal.days.start(of: journal.today.adding(days: -JournalModel.windowDays))
        let old = await journal.allEntries().filter { $0.createdAt.date < windowStart }
        XCTAssertGreaterThan(old.count, 2)
        let (edited, deleted) = (old[0], old[1])
        _ = await journal.allRecords(.moods)
        let revision = journal.wholeRevision

        let set = await journal.run(EntrySetContext.self, .init(entryId: edited.id, note: "Changed later"))
        XCTAssertEqual(set?.outcome, .applied)
        let gone = await journal.run(EntryDelete.self, .init(entryId: deleted.id), confirmed: true)
        XCTAssertEqual(gone?.outcome, .applied)
        let mood = await journal.run(
            MoodNew.self,
            .init(family: "joy", word: "content", strength: 3, note: nil, at: journal.clock().addingTimeInterval(-100 * 86400)))
        let moodID = try XCTUnwrap(mood?.refs.first { $0.collection == .moods }?.id)
        await journal.patching?.value

        let entries = await journal.allEntries()
        XCTAssertEqual(entries.first { $0.id == edited.id }?.content.note, "Changed later")
        XCTAssertNil(entries.first { $0.id == deleted.id })
        let moods = await journal.allRecords(.moods)
        XCTAssertNotNil(moods.first { $0.id == moodID })
        XCTAssertGreaterThan(journal.wholeRevision, revision)

        _ = await journal.run(MoodDelete.self, .init(moodId: moodID), confirmed: true)
        await journal.patching?.value
        let after = await journal.allRecords(.moods)
        XCTAssertNil(after.first { $0.id == moodID })
    }

    /// The gaps page and `day.markClean` must read "yesterday" the same way: an entry at 02:00 belongs to the
    /// evening before, so it leaves yesterday a gap and must not make "Nothing to add" a refusal.
    func testNothingToAddSavesYesterdayWithAnEntryBeforeFive() async throws {
        let journal = await PreviewJournal.model(.needsDue)
        let yesterday = journal.days.lateDay(of: journal.clock()).adding(days: -1)
        let habit = try XCTUnwrap(journal.needs.needs.first { $0.kind == .yesterdaysGaps }?.subjects.first)
        let early = journal.days.start(of: yesterday).addingTimeInterval(2 * 3600)
        let logged = await journal.run(EntryLog.self, .init(habitId: habit, quantity: 1, at: early))
        XCTAssertEqual(logged?.outcome, .applied)
        // The model hears writes through its listeners, after `run` returns. Until the entry is heard, the check
        // below and `day.markClean`'s `loggedOn` read a journal without it, and the test proves nothing.
        let entryID = try XCTUnwrap(logged?.refs.first { $0.collection == .activities }?.id)
        await until { journal.entries.contains { $0.id == entryID } }
        XCTAssertNotNil(journal.entry(entryID))

        let gaps = try XCTUnwrap(journal.needs.needs.first { $0.kind == .yesterdaysGaps })
        XCTAssertTrue(gaps.subjects.contains(habit))
        let clean = await journal.run(DayMarkClean.self, .init(day: yesterday.text, habitIds: gaps.subjects))
        XCTAssertEqual(clean?.outcome, .applied)
        await until { journal.dayStates.contains { $0.day == yesterday.text } }
        XCTAssertNil(journal.needs.needs.first { $0.kind == .yesterdaysGaps })
    }

    private func until(_ done: () -> Bool) async {
        for _ in 0..<100 where !done() { try? await Task.sleep(for: .milliseconds(50)) }
    }

    func testASlowOlderReadIsAskedAgainUntilTheServerAnswers() async throws {
        let server = SlowServer()
        let journal = await PreviewJournal.model(.longHistory) { SlowOlderSource(inner: $0, server: server) }
        let year = TrendsSelection(subject: ChartSpec.Series(.habit, id: journal.habits[0].id), range: .year).spec
        let windowStart = journal.days.start(of: journal.today.adding(days: -JournalModel.windowDays))
        let revision = journal.wholeRevision

        let slow = await journal.rangeRead(year)
        XCTAssertNotEqual(slow.coverage, .complete)
        XCTAssertTrue(slow.history.entries.allSatisfy { $0.createdAt.date >= windowStart })

        server.answer()
        for _ in 0..<400 where journal.wholeRevision == revision { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertGreaterThan(journal.wholeRevision, revision)
        let answered = await journal.rangeRead(year)
        XCTAssertEqual(answered.coverage, .complete)
        XCTAssertTrue(answered.history.entries.contains { $0.createdAt.date < windowStart })
    }

    func testHomeReturnsTheDayToToday() async {
        let journal = await PreviewJournal.model()
        let app = AppModel(preview: .ready, journal: journal)
        journal.day = journal.today.adding(days: -3)
        app.navigator.open(.settings)
        app.navigator.start(.habitNew)

        app.home()

        XCTAssertEqual(journal.day, journal.today)
        XCTAssertTrue(app.navigator.path.isEmpty)
        XCTAssertNil(app.navigator.flow)
    }

    func testFirstRunKeepsItsAreasForEachSignIn() async throws {
        let suite = "PenchantTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let backend = PeopleBackend()
        let app = AppModel(backend: backend, defaults: defaults)
        app.start()

        try await signIn("a", app, backend)
        XCTAssertNil(app.trackedAreas)
        app.finishFirstRun(areas: [.habits, .mood])
        XCTAssertEqual(app.trackedAreas, [.habits, .mood])
        XCTAssertEqual(app.phase, .ready)

        try await signIn("b", app, backend)
        XCTAssertNil(app.trackedAreas)
        app.finishFirstRun(areas: [.food])

        try await signIn("a", app, backend)
        XCTAssertEqual(app.trackedAreas, [.habits, .mood])
    }

    func testBeginningAnEraseLetsTheConversationAndCoachGo() async throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let backend = OpeningBackend(deviceFiles: dir)
        let app = AppModel(backend: backend, defaults: try XCTUnwrap(UserDefaults(suiteName: "PenchantTests.\(UUID())")))
        app.start()
        backend.feed.continuation.yield(Person(uid: "u", emailVerified: true))
        for _ in 0..<400 where app.coach == nil || app.phase == .starting { try await Task.sleep(for: .milliseconds(5)) }
        weak let conversation = app.conversation
        weak let coach = app.coach
        XCTAssertNotNil(conversation)
        XCTAssertNotNil(coach)

        let weeks = try XCTUnwrap(app.journal?.deviceFile(.weeks))
        app.beginErase(appleCode: nil)
        XCTAssertEqual(app.phase, .erasing)
        XCTAssertTrue(app.sessionHost.refusesSaves)
        weeks.write(Data("x".utf8))
        XCTAssertFalse(FileManager.default.fileExists(atPath: weeks.url.path))
        for _ in 0..<400 where conversation != nil || coach != nil { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertNil(conversation)
        XCTAssertNil(coach)

        app.abandonErase()
        XCTAssertEqual(app.phase, .ready)
        XCTAssertNotNil(app.conversation)
        XCTAssertFalse(app.sessionHost.refusesSaves)
        weeks.write(Data("x".utf8))
        XCTAssertTrue(FileManager.default.fileExists(atPath: weeks.url.path))
    }

    /// The keychain's key opens the journal before the server is asked. When the server names another, the journal must
    /// close, or what is written next is sealed under a key no record names.
    func testAnotherKeyOnTheServerClosesTheJournalAndTheRightOneOpensIt() async throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let keys = AsyncStream<KeyState>.makeStream()
        let backend = OpeningBackend(deviceFiles: dir, keys: keys.stream)
        let app = AppModel(backend: backend, defaults: try XCTUnwrap(UserDefaults(suiteName: "PenchantTests.\(UUID())")))
        app.start()
        backend.feed.continuation.yield(Person(uid: "u", emailVerified: true))
        func stored() -> StoredKey { StoredKey(journalKey: .generate(), recoveryKey: .generate(), location: .thisDevice) }
        keys.continuation.yield(.ready(stored()))
        for _ in 0..<400 where app.journal == nil { try await Task.sleep(for: .milliseconds(5)) }
        let wrong = try XCTUnwrap(app.journal)
        let file = try XCTUnwrap(wrong.deviceFile(.weeks))

        let right = stored()
        let record = KeyRecord(journalKey: right.journalKey, recoveryKey: right.recoveryKey!, uid: "u", now: Date())
        keys.continuation.yield(.needsRecovery(record, otherKeyHere: true))
        for _ in 0..<400 where app.journal != nil { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertNil(app.journal)
        XCTAssertNil(app.conversation)
        XCTAssertEqual(app.phase, .needsRecoveryKey(otherKeyHere: true))
        XCTAssertEqual(app.person?.uid, "u")
        file.write(Data("x".utf8))
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.url.path), "the closed journal still writes")

        keys.continuation.yield(.ready(right))
        for _ in 0..<400 where app.journal == nil { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertNotNil(app.journal)
        XCTAssertFalse(app.journal === wrong)
    }

    func testNeedStateIsKeptSealedOnThePhoneForEachSignIn() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let sealer = try Sealer(key: Data(repeating: 7, count: 32))
        let source = PreviewSource(uid: "u", store: PreviewStore(sealer: sealer, start: Date()), deviceFiles: dir)

        let first = JournalModel(source: source)
        let id = NeedID(kind: .verifyEmail, subject: nil, day: first.today)
        first.needState.putAway[id] = .distantFuture
        first.notNow()
        first.close()

        let raw = try Data(contentsOf: dir.appending(path: "need-state"))
        XCTAssertNil(raw.range(of: Data("verifyEmail".utf8)))
        let second = JournalModel(source: source)
        XCTAssertEqual(second.needState.putAway[id], .distantFuture)
        XCTAssertNotNil(second.needState.notNow)
        second.close()

        let other = PreviewSource(uid: "v", store: PreviewStore(sealer: sealer, start: Date()), deviceFiles: dir)
        let third = JournalModel(source: other)
        XCTAssertTrue(third.needState.putAway.isEmpty)
        third.close()
    }

    func testCheckInsAndStillThereShareTheDailyCeiling() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/London")!
        let days = DayModel(timeZone: calendar.timeZone)
        let noon = calendar.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 12))!
        func note(_ id: String, _ kind: PlannedNotification.Kind, _ hours: Double) -> PlannedNotification {
            PlannedNotification(id: id, kind: kind, fireAt: noon.addingTimeInterval(hours * 3600), title: "", body: "")
        }
        let pending = [note("a", .checkIn, 1), note("b", .checkIn, 3), note("c", .stillThere, 2), note("x", .checkIn, 24)]
        let delivered = [note("d", .checkIn, -3), note("e", .stillThere, -2)]

        XCTAssertEqual(NotificationBudget.perDay, 6)
        XCTAssertEqual(NotificationBudget.room(on: noon, pending: pending, delivered: delivered, days: days), 1)
        XCTAssertEqual(
            NotificationBudget.room(
                on: noon, pending: pending + [note("f", .stillThere, 4)], delivered: delivered, days: days), 0)
        XCTAssertEqual(
            NotificationBudget.room(on: noon.addingTimeInterval(86400), pending: pending, delivered: delivered, days: days), 5)
    }

    @MainActor func testAnHourlyPaceKeepsWithinWhatIOSHoldsAndLeavesRoomForTheRest() {
        let settings = SettingsModel(uid: "u", defaults: nil)
        settings.set([.checkInPace: .name("hourly"), .checkInWindowStart: .number(8 * 60), .checkInWindowEnd: .number(20 * 60)])
        let plan = CheckInSchedule.Plan(settings)
        XCTAssertEqual(plan.perDay, 12)
        XCTAssertEqual(CheckInSchedule.daysAhead(plan), 2)
        settings.set([.checkInWindowStart: .number(0), .checkInWindowEnd: .number(22 * 60)])
        let long = CheckInSchedule.Plan(settings)
        XCTAssertLessThanOrEqual(long.perDay * CheckInSchedule.daysAhead(long), CheckInSchedule.mostWaiting)

        let noon = Date(timeIntervalSince1970: 1_797_000_000)
        let hourly = (0..<12).map { PlannedNotification(id: "c\($0)", kind: .checkIn, fireAt: noon, title: "", body: "") }
        XCTAssertEqual(NotificationBudget.room(on: noon, pending: hourly, delivered: [], days: DayModel(timeZone: .gmt)), 3)
    }

    func testANewAccountHasCheckInsOff() {
        XCTAssertEqual(SettingsModel(uid: "u", defaults: nil).checkInPace, .off)
    }

    private func signIn(_ uid: String, _ app: AppModel, _ backend: PeopleBackend) async throws {
        backend.feed.continuation.yield(Person(uid: uid, emailVerified: true))
        for _ in 0..<400 where app.person?.uid != uid { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertEqual(app.person?.uid, uid)
    }
}

/// Signs in whoever the test yields and opens a preview journal for them at once.
private struct OpeningBackend: Backend {
    let feed = AsyncStream<Person?>.makeStream()
    let deviceFiles: URL
    var keys: AsyncStream<KeyState>?
    let key = JournalKey.generate()

    func people() -> AsyncStream<Person?> { feed.stream }
    func signIn(email: String, password: String) async -> SignInFailure? { .offline }
    func createAccount(email: String, password: String) async -> SignInFailure? { .offline }
    func signInWithApple(idToken: String, rawNonce: String, fullName: PersonNameComponents?) async -> SignInFailure? {
        .offline
    }
    func keyStates(uid: String, newJournalConfirmed: Bool) -> AsyncStream<KeyState> {
        if let keys { return keys }
        let stored = StoredKey(journalKey: key, recoveryKey: nil, location: .thisDevice)
        return AsyncStream { $0.yield(.ready(stored)) }
    }
    func unlock(uid: String, record: KeyRecord, recoveryKey: RecoveryKey) throws -> StoredKey? { nil }
    func startNewJournal(uid: String, replacing record: KeyRecord) async throws -> StoredKey {
        throw KeyDirectoryError.unavailable
    }
    func open(uid: String, key: StoredKey) throws -> any JournalSource {
        PreviewSource(uid: uid, store: PreviewStore(sealer: key.journalKey.sealer, start: Date()), deviceFiles: deviceFiles)
    }
    func signOut(_ source: (any JournalSource)?, discardUnsynced: Bool) async -> SignOutFailure? { nil }
    func sendVerificationEmail() async -> Bool { true }
    func reloadPerson() async -> Person? { nil }
    var account: (any AccountBackend)? { PreviewAccountBackend() }
}

/// Signs in whoever the test yields; never finds a journal key.
private struct PeopleBackend: Backend {
    let feed = AsyncStream<Person?>.makeStream()

    func people() -> AsyncStream<Person?> { feed.stream }
    func signIn(email: String, password: String) async -> SignInFailure? { .offline }
    func createAccount(email: String, password: String) async -> SignInFailure? { .offline }
    func signInWithApple(idToken: String, rawNonce: String, fullName: PersonNameComponents?) async -> SignInFailure? {
        .offline
    }
    func keyStates(uid: String, newJournalConfirmed: Bool) -> AsyncStream<KeyState> { AsyncStream { _ in } }
    func unlock(uid: String, record: KeyRecord, recoveryKey: RecoveryKey) throws -> StoredKey? { nil }
    func startNewJournal(uid: String, replacing record: KeyRecord) async throws -> StoredKey {
        throw KeyDirectoryError.unavailable
    }
    func open(uid: String, key: StoredKey) throws -> any JournalSource { throw KeyDirectoryError.unavailable }
    func signOut(_ source: (any JournalSource)?, discardUnsynced: Bool) async -> SignOutFailure? { nil }
    func sendVerificationEmail() async -> Bool { true }
    func reloadPerson() async -> Person? { nil }
}

/// Whether the server has answered the read of what lies before the window.
private final class SlowServer: @unchecked Sendable {
    private let lock = NSLock()
    private var answered = false

    func answer() { lock.withLock { answered = true } }
    var hasAnswered: Bool { lock.withLock { answered } }
}

/// The preview journal behind a server that answers the older read only when told: until then that read has the
/// cache's empty rows.
private struct SlowOlderSource: JournalSource {
    let inner: PreviewSource
    let server: SlowServer

    var uid: String { inner.uid }
    var journal: any Journal { inner.journal }
    var sealer: Sealer { inner.sealer }
    func habits() -> AsyncStream<Snapshot<Habit>> { inner.habits() }
    func records(_ collection: StoreCollection, from: Date) -> AsyncStream<Snapshot<SealedRecord>> {
        inner.records(collection, from: from)
    }
    func habitEntries(habitID: String, through: Timestamp?, limit: Int) async -> Snapshot<Entry> {
        await inner.habitEntries(habitID: habitID, through: through, limit: limit)
    }
    func refusedChanges() -> AsyncStream<[RefusedChange]> { inner.refusedChanges() }
    func dismiss(_ change: RefusedChange) async { await inner.dismiss(change) }
    func recoveryKey() -> AsyncStream<RecoveryKeyFacts> { inner.recoveryKey() }
    func markRecoveryKeySaved() async -> Bool { await inner.markRecoveryKeySaved() }

    func entries(from: Date, to: Date) -> AsyncStream<Snapshot<Entry>> {
        guard to != .distantFuture else { return inner.entries(from: from, to: to) }
        let (stream, continuation) = AsyncStream<Snapshot<Entry>>.makeStream()
        let rows = inner.entries(from: from, to: to)
        let task = Task { [server] in
            continuation.yield(Snapshot(rows: [], fromCache: true))
            while !server.hasAnswered {
                try? await Task.sleep(for: .milliseconds(20))
                if Task.isCancelled { return }
            }
            for await snapshot in rows {
                continuation.yield(snapshot)
                return
            }
        }
        continuation.onTermination = { _ in task.cancel() }
        return stream
    }
}
