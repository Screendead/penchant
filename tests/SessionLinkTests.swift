import Engine
import Store
import Wire
import XCTest

@testable import Penchant

/// A Watch that opens when asked, remembers what it was told and says what the test makes it say.
private final class WristStandIn: WatchWorkoutLinking, @unchecked Sendable {
    private let lock = NSLock()
    private var heard: [LiveMessage] = []
    private var lists: [TrainToday] = []
    private let opens: Bool
    private let stream = AsyncStream<LiveMessage>.makeStream()

    init(opens: Bool = true) { self.opens = opens }

    var sent: [LiveMessage] { lock.withLock { heard } }
    var published: TrainToday? { lock.withLock { lists.last } }
    func push(_ today: TrainToday) async { lock.withLock { lists.append(today) } }
    func send(_ message: LiveMessage) async -> Bool {
        lock.withLock { heard.append(message) }
        return message.kindRead == .begin ? opens : true
    }
    func messages() -> AsyncStream<LiveMessage> { stream.stream }

    func say(_ kind: LiveMessage.Kind, at: Date, _ fill: (inout LiveMessage) -> Void = { _ in }) {
        var m = LiveMessage(kind)
        m.at = at.timeIntervalSince1970
        fill(&m)
        stream.continuation.yield(m)
    }
}


/// The phone's session and the Watch's workout as one session: nothing joined them once, and every screen of both
/// still drew.
@MainActor final class SessionLinkTests: XCTestCase {
    /// The host holds its journal weakly, as the app model owns it.
    private var journal: JournalModel?

    /// A real strength session: a warm-up of several moves, then sets with dumbbells.
    private func plan() -> SessionPlan {
        var plan = weekSessions(6, equipment: [.dumbbells], cardio: .running).first { $0.kind == .strength }!
        plan.hrStop = 90
        return plan
    }

    private func until(_ what: String, _ met: () -> Bool) async throws {
        for _ in 0..<300 where !met() { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertTrue(met(), what)
    }

    /// Next goes through the warm-up move by move.
    private func toTheFirstSet(_ host: SessionHost, _ next: () -> Void) async throws {
        for _ in 0..<12 where host.run?.phase != .waiting {
            next()
            try await Task.sleep(for: .milliseconds(30))
        }
        try await until("a set waits") { host.run?.phase == .waiting }
    }

    private func host(_ wrist: WristStandIn, present: Bool = true) async -> (SessionHost, JournalModel) {
        let journal = await PreviewJournal.model(.switchBuild)
        self.journal = journal
        let host = SessionHost()
        host.attach(journal, workouts: PreviewWorkouts(), watch: wrist, notifier: PreviewNotifier(), watchPresent: { present })
        return (host, journal)
    }

    func testTheWristsButtonsAndHeartReachTheSession() async throws {
        let wrist = WristStandIn()
        let (host, journal) = await host(wrist)
        try host.start(plan(), ref: nil, from: .phone)
        try await until("the Watch is asked, then told the first step") { wrist.sent.contains { $0.kindRead == .cue } }
        let begin = try XCTUnwrap(wrist.sent.first { $0.kindRead == .begin })
        // Beats, not the percentage a session stores.
        let most = try XCTUnwrap(journal.sessionPerson.hrMax)
        XCTAssertEqual(begin.max.map(Int.init), most)
        XCTAssertEqual(begin.ceiling.map(Int.init), Bounds.stopBpm(plan(), hrMax: most))
        XCTAssertEqual(host.recorder, .watch)

        wrist.say(.vitals, at: journal.clock()) { $0.bpm = 118 }
        try await until("the heart rate shows") { host.run?.heart.now == 118 }
        try await toTheFirstSet(host) { wrist.say(.command, at: journal.clock()) { $0.c = "next" } }
        let offered = host.run?.draft(host.run?.step ?? 0)
        wrist.say(.command, at: journal.clock()) { $0.c = "done" }
        try await until("Done on the wrist logs the set") { host.run?.sets.count == 1 && host.run?.current?.kind == .rest }
        XCTAssertNotNil(offered)
        XCTAssertEqual(host.run?.sets.first, offered)
        wrist.say(.command, at: journal.clock()) { $0.c = "pause" }
        try await until("Pause on the wrist holds the session") { host.run?.paused == true }
        wrist.say(.state, at: journal.clock()) { $0.st = "running" }
        try await until("the Watch going on lets it go on") { host.run?.paused == false }
    }

    func testAPauseOnThePhonePausesTheWorkout() async throws {
        let wrist = WristStandIn()
        let (host, _) = await host(wrist)
        try host.start(plan(), ref: nil, from: .phone)
        try await until("the Watch records") { host.recorder == .watch }
        host.apply(.pause)
        try await until("the workout is paused") { wrist.sent.contains { $0.command == .pause } }
        host.apply(.resume)
        try await until("and goes on") { wrist.sent.contains { $0.command == .resume } }
    }

    func testEndingOnTheWristSavesTheLogWithItsHeart() async throws {
        let wrist = WristStandIn()
        let (host, journal) = await host(wrist)
        let before = journal.sessionLogs.count
        try host.start(plan(), ref: nil, from: .phone)
        try await until("the Watch records") { host.recorder == .watch }
        try await toTheFirstSet(host) { host.apply(.next) }
        wrist.say(.command, at: journal.clock()) { $0.c = "done" }
        try await until("a set is done") { host.run?.sets.count == 1 }
        wrist.say(.vitals, at: journal.clock()) { $0.bpm = 131 }
        try await until("the heart is read") { host.run?.heart.now == 131 }
        wrist.say(.command, at: journal.clock()) { $0.c = "end" }
        try await until("the session is over and saved") { host.run == nil && journal.sessionLogs.count == before + 1 }
        XCTAssertEqual(journal.sessionLogs.last?.heart?.avgBpm, 131)
        XCTAssertNotNil(host.endedOnWrist)
    }

    func testWithNoWatchThePhoneRecords() async throws {
        let wrist = WristStandIn()
        let (host, _) = await host(wrist, present: false)
        try host.start(plan(), ref: nil, from: .phone)
        try await until("the phone takes the workout") { host.recorder != .asking }
        XCTAssertFalse(wrist.sent.contains { $0.kindRead == .begin })
    }

    func testTodaysSessionsReachTheWristAndOneStartsThere() async throws {
        let wrist = WristStandIn()
        let (host, journal) = await host(wrist)
        try await until("a list is published") { wrist.published != nil }
        let next = try XCTUnwrap(journal.scheduled(count: 3).first)
        XCTAssertEqual(wrist.published?.day, wireDayKey(journal.clock(), .current))
        wrist.say(.state, at: journal.clock()) {
            $0.st = "running"
            $0.by = "watch"
            $0.id = next.wireID
            $0.t0 = journal.clock().timeIntervalSince1970
        }
        try await until("the session runs on the phone too") { host.run?.plan.key == next.plan.key }
        XCTAssertEqual(host.recorder, .watch)
        try await until("the wrist hears its first step") { wrist.sent.contains { $0.kindRead == .cue } }
    }
}
