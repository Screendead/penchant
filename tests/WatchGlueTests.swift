import Wire
import XCTest

@testable import Penchant

@MainActor final class WatchGlueTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_797_674_400)
    private let wine = WatchContext.Habit(
        id: "wine", name: "Wine", unitOne: "glass", unitOther: "glasses", slot: 0, style: "filled", today: 3)

    private func model(day: String, sender: RecordingSender = RecordingSender()) -> WatchModel {
        let now = now
        let model = WatchModel(
            context: WatchContext(uid: "u1", day: day, habits: [wine], received: []), sender: sender, clock: { now })
        model.calendar.timeZone = TimeZone(identifier: "UTC")!
        return model
    }

    func testAReportedDayCountsThePhoneAndThisWatch() {
        let model = model(day: "2026-12-19")
        model.log(wine)
        XCTAssertFalse(model.phoneDayIsStale)
        XCTAssertEqual(model.today(wine), 4)
    }

    func testADayThePhoneHasNotReportedCountsOnlyThisWatch() {
        let model = model(day: "2026-12-18")
        model.log(wine)
        XCTAssertTrue(model.phoneDayIsStale)
        XCTAssertEqual(model.today(wine), 1)
    }

    func testLogsTravelInMillisecondsOnce() {
        let sender = RecordingSender()
        let model = model(day: "2026-12-19", sender: sender)
        model.log(wine)
        XCTAssertEqual(sender.sent.last?.dictionary["at"] as? Double, now.timeIntervalSince1970 * 1000)
        XCTAssertEqual(sender.sent.last.flatMap { WatchMessage(dictionary: $0.dictionary) }?.at, now.timeIntervalSince1970)
        XCTAssertNotNil(model.undoable)
        model.undo()
        XCTAssertEqual(sender.sent.last?.op, .undo)
        XCTAssertEqual(sender.sent.last?.dictionary["at"] as? Double, now.timeIntervalSince1970 * 1000)
    }

    func testUndoStaysOnceThePhoneHasCountedTheLog() {
        let sender = RecordingSender()
        let model = model(day: "2026-12-19", sender: sender)
        model.log(wine)
        var counted = WatchContext(uid: "u1", day: "2026-12-19", habits: [wine], received: [])
        counted.received = sender.sent.map(\.id)
        model.take(counted.dictionary)
        XCTAssertTrue(model.uncounted.isEmpty)
        model.undo()
        XCTAssertEqual(sender.sent.map(\.op), [.log, .undo])
        XCTAssertNil(model.undoable)
    }

    /// A recovery the iPhone keeps going for the heart is kept going here, for as long and no longer.
    func testAHeldRecoveryIsNotLeftBeforeThePhoneLeavesIt() {
        let t = now.timeIntervalSince1970
        var cue = TrainCue(n: 1, title: "Easy", ends: t, s: "3.0", ahead: [TrainStep(s: "4.0", title: "Hard", secs: 60)], hold: 60)
        XCTAssertEqual(cue.shown(at: now.addingTimeInterval(59)).s, "3.0")
        XCTAssertEqual(cue.shown(at: now.addingTimeInterval(61)).s, "4.0")
        cue.hold = nil
        XCTAssertEqual(cue.shown(at: now.addingTimeInterval(1)).s, "4.0")
    }

    func testACheckInIsNotShownBeforeItsMoment() {
        let t = now.timeIntervalSince1970
        let early = WatchModel(
            context: WatchContext(uid: "u1", day: "2026-12-19", habits: [], received: []),
            extras: WatchExtras(
                caps: [WatchExtras.checkInCap], checkIn: DueCheckIn(id: "c", promptedAt: t + 60, closesAt: t + 600),
                theme: "paper"),
            sender: RecordingSender(), clock: { [now] in now })
        XCTAssertNil(early.checkIn)
    }

    func testTheFeedWakesAtTheCheckInsNextEdge() {
        let t = now.timeIntervalSince1970
        let due = DueCheckIn(id: "c", promptedAt: t + 60, closesAt: t + 600)
        XCTAssertEqual(SurfaceFeed.nextBoundary(due, now: now), Date(timeIntervalSince1970: t + 60))
        XCTAssertEqual(
            SurfaceFeed.nextBoundary(due, now: now.addingTimeInterval(120)), Date(timeIntervalSince1970: t + 600))
        XCTAssertNil(SurfaceFeed.nextBoundary(due, now: now.addingTimeInterval(700)))
    }
}

private final class RecordingSender: WatchSending, @unchecked Sendable {
    var sent: [WatchMessage] = []
    func send(_ message: WatchMessage) { sent.append(message) }
    func send(_ answer: WatchCheckInAnswer) async -> Bool { true }
    func cancel(id: String) -> Bool { false }
}
