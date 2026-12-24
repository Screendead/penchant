import Actions
import Store
import Wire
import XCTest

@testable import Penchant

/// A log made on the wrist is never lost and never counted twice, whatever dies in between.
@MainActor final class WatchIntakeTests: XCTestCase {
    private var suite = ""
    private var defaults = UserDefaults()

    override func setUp() async throws {
        suite = "WatchIntakeTests.\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    }

    override func tearDown() async throws { defaults.removePersistentDomain(forName: suite) }

    private func log(_ n: Int, uid: String = PreviewJournal.uid, habit: String = "wine", op: WatchMessage.Op = .log) -> WatchMessage {
        WatchMessage(
            op: op, id: String(format: "watchLog%012d", n), uid: uid, viceID: habit,
            at: PreviewJournal.now.timeIntervalSince1970 - 60)
    }

    func testALogThatArrivesBeforeTheAppIsOpenOutlivesTheProcess() {
        XCTAssertTrue(WatchIntake(defaults, now: PreviewJournal.now).receive(log(1)).isEmpty)
        // The process ends; the next one says who is signed in.
        let next = WatchIntake(defaults, now: PreviewJournal.now)
        let handed = next.signedIn(as: PreviewJournal.uid)
        XCTAssertEqual(handed.map(\.requestId), [log(1).id])
        XCTAssertTrue(next.signedIn(as: PreviewJournal.uid).isEmpty, "handed on once in a run")
        // It ends again before the journal had it.
        let third = WatchIntake(defaults, now: PreviewJournal.now)
        XCTAssertEqual(third.signedIn(as: PreviewJournal.uid).count, 1)
        third.finished(handed[0])
        XCTAssertTrue(WatchIntake(defaults, now: PreviewJournal.now).signedIn(as: PreviewJournal.uid).isEmpty)
        XCTAssertTrue(third.receive(log(1)).isEmpty, "a second delivery of a finished log")
    }

    func testAnUndoRunsOnlyForALogThatArrived() {
        let intake = WatchIntake(defaults, now: PreviewJournal.now)
        _ = intake.signedIn(as: PreviewJournal.uid)
        XCTAssertTrue(intake.receive(log(2, op: .undo)).isEmpty)
        let logged = intake.receive(log(1))
        XCTAssertEqual(logged.count, 1)
        // While its log is still in hand.
        let undo = intake.receive(log(1, op: .undo))
        XCTAssertEqual(undo.map(\.kind), [.undo])
        intake.finished(logged[0])
        intake.finished(undo[0])
        XCTAssertTrue(intake.isEmpty)
    }

    func testAnotherAccountsLogWaitsAWeekForIt() {
        let intake = WatchIntake(defaults, now: PreviewJournal.now)
        _ = intake.signedIn(as: nil)
        XCTAssertTrue(intake.receive(log(1, uid: "someone-else")).isEmpty)
        XCTAssertTrue(intake.signedIn(as: PreviewJournal.uid).isEmpty)
        XCTAssertEqual(intake.signedIn(as: "someone-else").map(\.requestId), [log(1).id])
        let late = WatchIntake(defaults, now: PreviewJournal.now.addingTimeInterval(8 * 86_400))
        XCTAssertTrue(late.signedIn(as: "someone-else").isEmpty)
    }

    func testTheWatchHearsOfItsLogAgainAfterARelaunch() async throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: suite)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let journal = await PreviewJournal.model()
        let habit = journal.habits[0].id
        let app = AppModel(preview: .ready, journal: journal)
        func request() throws -> ActionRequest {
            try XCTUnwrap(PhoneWatchLink.request(log(1, habit: habit), uid: PreviewJournal.uid))
        }
        let host = SurfaceHost(files: SurfaceFiles(directory: dir), defaults: defaults)
        host.app = app
        let first = await host.perform(try request())
        XCTAssertEqual(first.result, .done)
        for _ in 0..<200 where journal.entry(log(1).id) == nil { try await Task.sleep(for: .milliseconds(10)) }

        let relaunched = SurfaceHost(files: SurfaceFiles(directory: dir), defaults: defaults)
        XCTAssertEqual(relaunched.receivedFromWatch, [log(1).id])
        relaunched.forget()
        XCTAssertTrue(SurfaceHost(files: SurfaceFiles(directory: dir), defaults: defaults).receivedFromWatch.isEmpty)
        // Killed after the write and before the Watch was told: the second delivery tells it.
        relaunched.app = app
        let second = await relaunched.perform(try request())
        XCTAssertEqual(second.result, .done)
        XCTAssertEqual(relaunched.receivedFromWatch, [log(1).id])
        XCTAssertEqual(journal.entries.filter { $0.id == log(1).id }.count, 1)
    }

    func testTheWatchKeepsItsUncountedLogsAndItsComplicationCountsThem() {
        let wine = WatchContext.Habit(
            id: "wine", name: "Wine", unitOne: "glass", unitOther: "glasses", slot: 0, style: "filled", today: 3)
        let now = PreviewJournal.now
        let context = WatchContext(uid: "u1", day: WatchContextEntry.dayKey(now), habits: [wine], received: [])
        var saved: [WatchMessage] = []
        let model = WatchModel(context: context, sender: PreviewWatchSender(), clock: { now })
        model.keep = { saved = $0 }
        model.log(wine)
        XCTAssertEqual(saved.count, 1)

        let relaunched = WatchModel(context: context, sender: PreviewWatchSender(), clock: { now })
        relaunched.keep = { saved = $0 }
        relaunched.restore(saved)
        XCTAssertEqual(relaunched.total(wine), 4)
        XCTAssertEqual(WatchContextEntry(date: now, context: context, extras: WatchExtras(), habit: wine, uncounted: saved).total, 4)
        XCTAssertEqual(
            WatchContextEntry(date: now.addingTimeInterval(86_400), context: context, extras: WatchExtras(), habit: wine, uncounted: saved).total, 0)

        var counted = context
        counted.received = [saved[0].id]
        relaunched.take(counted.dictionary)
        XCTAssertTrue(saved.isEmpty)
    }
}
