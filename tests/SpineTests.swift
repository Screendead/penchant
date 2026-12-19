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

    private func signIn(_ uid: String, _ app: AppModel, _ backend: PeopleBackend) async throws {
        backend.feed.continuation.yield(Person(uid: uid, emailVerified: true))
        for _ in 0..<400 where app.person?.uid != uid { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertEqual(app.person?.uid, uid)
    }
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
