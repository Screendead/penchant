import Engine
import Store
import Wire
import XCTest

@testable import Penchant

/// A Watch that opens when asked, remembers what it was told and says what the test makes it say.
private final class WristStandIn: WatchWorkoutLinking, @unchecked Sendable {
    /// What a start asked from the phone meets: a workout that runs, a Watch that never opens, one that opens and says
    /// nothing, or one that opens and cannot start.
    enum Answer { case runs, shut, silent, fails }

    private let lock = NSLock()
    private var heard: [LiveMessage] = []
    private var lists: [TrainToday] = []
    private let answer: Answer
    private let stream = AsyncStream<LiveMessage>.makeStream()

    init(_ answer: Answer = .runs) { self.answer = answer }

    var sent: [LiveMessage] { lock.withLock { heard } }
    var published: TrainToday? { lock.withLock { lists.last } }
    func told(_ kind: LiveMessage.Kind) -> [LiveMessage] { sent.filter { $0.kindRead == kind } }
    func push(_ today: TrainToday) async { lock.withLock { lists.append(today) } }
    func send(_ message: LiveMessage) async { lock.withLock { heard.append(message) } }
    func open(_ begin: LiveMessage) async -> Bool {
        lock.withLock { heard.append(begin) }
        switch answer {
        case .runs: running(begin)
        case .fails: say(.failed, at: Date()) { $0.why = "health" }
        case .shut: return false
        case .silent: break
        }
        return true
    }
    func messages() -> AsyncStream<LiveMessage> { stream.stream }

    /// The workout asked for with `begin` is up; `run` is the name the Watch gave it, before it has the phone's.
    func running(_ begin: LiveMessage, run: String? = nil) {
        say(.state, at: Date()) {
            $0.st = "running"
            $0.by = "phone"
            $0.id = begin.id
            $0.run = run ?? begin.run
        }
    }

    func say(_ kind: LiveMessage.Kind, at: Date, _ fill: (inout LiveMessage) -> Void = { _ in }) {
        var m = LiveMessage(kind)
        m.at = at.timeIntervalSince1970
        fill(&m)
        stream.continuation.yield(m)
    }
}

/// The phone's own workout: whether it was started, and whether it was kept.
private final class PhoneStandIn: WorkoutRunning, @unchecked Sendable {
    private let lock = NSLock()
    private var starts = 0
    private var ends: [Bool] = []
    private var sink: AsyncStream<WorkoutEvent>.Continuation?
    /// iOS's Health question is up until it is answered.
    private var question = false
    func ask(_ on: Bool) { lock.withLock { question = on } }

    var started: Int { lock.withLock { starts } }
    /// Whether a workout runs now, and each finished one's fate.
    var running: Bool { lock.withLock { sink != nil } }
    var ended: [Bool] { lock.withLock { ends } }

    /// Health never says whether it has to ask.
    private var mute = false
    func silence() { lock.withLock { mute = true } }

    func willAsk() async -> Bool {
        while lock.withLock({ mute }), !Task.isCancelled { try? await Task.sleep(for: .milliseconds(10)) }
        return lock.withLock { question }
    }
    func connect() async -> Bool {
        while await willAsk() { try? await Task.sleep(for: .milliseconds(10)) }
        return true
    }
    func start(id: String, kind: String, activity: String, at: Date) async -> AsyncStream<WorkoutEvent> {
        let (stream, sink) = AsyncStream.makeStream(of: WorkoutEvent.self)
        lock.withLock {
            starts += 1
            self.sink = sink
        }
        return stream
    }
    func pause() async {}
    func resume() async {}
    func end(save: Bool) async {
        lock.withLock {
            guard sink != nil else { return }
            ends.append(save)
            sink?.finish()
            sink = nil
        }
    }
    func recovered() async -> String? { nil }
}

/// A clock the test moves by hand.
private final class HandClock: @unchecked Sendable {
    private let lock = NSLock()
    private var time = PreviewJournal.now
    var now: Date { lock.withLock { time } }
    func pass(_ seconds: TimeInterval) { lock.withLock { time += seconds } }
}

/// The phone's session and the Watch's workout as one session: nothing joined them once, and every screen of both
/// still drew.
@MainActor final class SessionLinkTests: XCTestCase {
    /// The host holds its journal weakly, as the app model owns it.
    private var journal: JournalModel?
    private let clock = HandClock()
    private let phone = PhoneStandIn()
    private var store: PreviewStore?
    private var suite = ""
    private var defaults = UserDefaults()

    override func setUp() async throws {
        suite = "SessionLinkTests.\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    }

    override func tearDown() async throws { defaults.removePersistentDomain(forName: suite) }

    /// A real strength session: a warm-up of several moves, then sets with dumbbells.
    private func plan(_ kind: SessionKind = .strength) -> SessionPlan {
        var plan = (6...16).lazy.flatMap { weekSessions($0, equipment: [.dumbbells], cardio: .running) }.first { $0.kind == kind }!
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

    private func openJournal(files: URL? = nil) async -> JournalModel {
        var source: PreviewSource?
        _ = await PreviewJournal.model(.switchBuild) {
            source = $0
            return $0
        }
        source!.deviceFiles = files
        let clock = clock
        let journal = JournalModel(
            source: source!, clock: { clock.now }, timeZone: PreviewJournal.timeZone, locale: PreviewJournal.locale)
        await journal.firstLoad()
        await journal.recordsLoaded()
        store = source!.store
        self.journal = journal
        return journal
    }

    private func host(_ wrist: WristStandIn, present: Bool = true) async -> (SessionHost, JournalModel) {
        let journal = await openJournal()
        let host = SessionHost(defaults: defaults)
        attach(host, journal, wrist, present: present)
        return (host, journal)
    }

    private func attach(_ host: SessionHost, _ journal: JournalModel, _ wrist: WristStandIn, present: Bool = true) {
        host.attach(journal, workouts: phone, watch: wrist, notifier: PreviewNotifier(), watchStatus: { WatchStatus(paired: true, appInstalled: present) })
    }

    /// Time for a word already sent to have been acted on.
    private func settle() async throws { try await Task.sleep(for: .milliseconds(150)) }

    /// A set's worth of session, so there is something to save.
    private func oneSet(_ host: SessionHost) async throws {
        try await toTheFirstSet(host) { host.apply(.next) }
        host.apply(.setDone(try XCTUnwrap(host.run?.draft(host.run?.step ?? 0))))
        XCTAssertEqual(host.run?.sets.count, 1)
    }

    /// The end of a workout begun and ended on the wrist, as the Watch queues it.
    private func wristEnd(_ session: ScheduledSession, minutes: Double, before now: Date) -> (inout LiveMessage) -> Void {
        {
            $0.st = "ended"
            $0.by = "watch"
            $0.id = session.wireID
            $0.t0 = now.timeIntervalSince1970 - minutes * 60
            $0.secs = minutes * 60
            $0.avg = 128
            $0.peak = 151
            $0.save = true
        }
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
        guard case .saved(let run)? = host.closed else { return XCTFail("the player was not told the session was saved") }
        XCTAssertEqual(run.id, journal.sessionLogs.last?.id)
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

    // MARK: Nothing lost

    func testAWatchThatCannotStartLeavesThePhoneRecording() async throws {
        let wrist = WristStandIn(.fails)
        let (host, _) = await host(wrist)
        try host.start(plan(), ref: nil, from: .phone)
        try await until("the phone records") { self.phone.running && host.recorder == .phone }
        await host.end(save: false)
    }

    func testAWatchThatSaysNothingLeavesThePhoneRecording() async throws {
        let wrist = WristStandIn(.silent)
        let (host, _) = await host(wrist)
        host.watchPatience = .milliseconds(200)
        try host.start(plan(), ref: nil, from: .phone)
        try await until("the phone records") { self.phone.running && host.quiet != nil && host.recorder == .phone }
        XCTAssertEqual(phone.started, 1)
        await host.end(save: false)
    }

    func testAWatchThatComesUpLateTakesOver() async throws {
        let wrist = WristStandIn(.shut)
        let (host, _) = await host(wrist)
        try host.start(plan(), ref: nil, from: .phone)
        try await until("the phone records") { self.phone.running }
        // It has its own name for the workout until it is told whose it is.
        wrist.running(try XCTUnwrap(wrist.told(.begin).first), run: "wrist-own")
        try await until("the Watch has it and the phone's workout is dropped") {
            host.recorder == .watch && self.phone.ended == [false]
        }
        try await until("and is told whose it is") { wrist.told(.begin).last?.run == host.run?.id && wrist.told(.begin).count == 2 }
        try await oneSet(host)
        await host.end(save: true)
        try await settle()
        XCTAssertEqual(phone.ended, [false], "one workout in Health, the Watch's")
    }

    func testASessionDoneOnTheWristAloneIsLoggedOnce() async throws {
        let wrist = WristStandIn()
        let (host, journal) = await host(wrist)
        let session = try XCTUnwrap(journal.scheduled(count: 7).first)
        let before = journal.sessionLogs.count
        clock.pass(session.at.timeIntervalSince(clock.now) + 3600)
        let end = wristEnd(session, minutes: 40, before: clock.now)
        let at = clock.now
        // The phone comes back the next day, and the word comes twice.
        clock.pass(86_400)
        wrist.say(.ended, at: at, end)
        wrist.say(.ended, at: at, end)
        try await until("the log is written") { journal.sessionLogs.count > before }
        try await settle()
        XCTAssertEqual(journal.sessionLogs.count, before + 1)
        let log = try XCTUnwrap(journal.sessionLogs.first { $0.ref == session.ref })
        XCTAssertEqual(log.sessionKey, session.plan.key)
        XCTAssertEqual(log.plannedFor, session.ref.map { String($0.prefix(10)) })
        XCTAssertEqual(log.loggedAtMs, Int64(at.timeIntervalSince1970 * 1000))
        XCTAssertEqual(log.heart?.avgBpm, 128)
        XCTAssertEqual(log.heart?.maxBpm, 151)
        XCTAssertNil(host.run)
        XCTAssertTrue(wrist.told(.begin).isEmpty, "a Watch that has finished is not told to begin")
    }

    func testAnEndHeardBeforeSignInIsLoggedAfterIt() async throws {
        let wrist = WristStandIn()
        let host = SessionHost(defaults: defaults)
        do {
            let gone = await openJournal()
            attach(host, gone, wrist)
            journal = nil
        }
        let journal = await openJournal()
        self.journal = nil
        let session = try XCTUnwrap(journal.scheduled(count: 7).first)
        clock.pass(session.at.timeIntervalSince(clock.now) + 3600)
        wrist.say(.ended, at: clock.now, wristEnd(session, minutes: 40, before: clock.now))
        try await settle()
        attach(host, journal, wrist)
        try await until("the log is written") { journal.sessionLogs.contains { $0.ref == session.ref } }
        XCTAssertNil(host.run)
    }

    func testAWorkoutHealthDidNotConfirmStillLeavesItsLog() async throws {
        let wrist = WristStandIn()
        let (host, journal) = await host(wrist)
        let before = journal.sessionLogs.count
        try host.start(plan(), ref: nil, from: .phone)
        try await until("the Watch records") { host.recorder == .watch }
        try await oneSet(host)
        wrist.say(.ended, at: clock.now) {
            $0.st = "ended"
            $0.by = "phone"
            $0.id = wrist.told(.begin).first?.id
            $0.save = false
        }
        try await until("the log is saved") { host.run == nil && journal.sessionLogs.count == before + 1 }
    }

    func testDoneLogsTheSetThePersonSeesWhenThePhoneSlept() async throws {
        let wrist = WristStandIn()
        let (host, _) = await host(wrist)
        try host.start(plan(), ref: nil, from: .phone)
        try await until("the Watch records") { host.recorder == .watch }
        try await oneSet(host)
        XCTAssertEqual(host.run?.current?.kind, .rest)
        let rest = try XCTUnwrap(host.run?.remaining(at: clock.now))
        // The rest ran out while the phone slept: its clock has not moved the run on when Done arrives.
        clock.pass(rest + 40)
        wrist.say(.command, at: clock.now) { $0.c = "done" }
        try await until("the second set is logged") { host.run?.sets.count == 2 }
        await host.end(save: false)
    }

    func testALogThatWillNotSaveLeavesTheSession() async throws {
        let wrist = WristStandIn()
        let (host, journal) = await host(wrist)
        let before = journal.sessionLogs.count
        try host.start(plan(), ref: nil, from: .phone)
        try await until("the Watch records") { host.recorder == .watch }
        try await oneSet(host)
        await store?.fill(true)
        await host.end(save: true)
        XCTAssertEqual(host.run?.sets.count, 1, "the session is still there to save")
        XCTAssertTrue(wrist.told(.end).isEmpty, "and the Watch has not been told to throw its workout away")
        await store?.fill(false)
        await host.end(save: true)
        try await until("it saves the second time") { journal.sessionLogs.count == before + 1 }
        XCTAssertNil(host.run)
    }

    func testSaveTappedTwiceSavesOnce() async throws {
        let wrist = WristStandIn()
        let (host, journal) = await host(wrist)
        let before = journal.sessionLogs.count
        try host.start(plan(), ref: nil, from: .phone)
        try await until("the Watch records") { host.recorder == .watch }
        try await oneSet(host)
        async let first = host.end(save: true)
        async let second = host.end(save: true)
        _ = await (first, second)
        try await until("one log") { journal.sessionLogs.count == before + 1 }
        try await settle()
        XCTAssertEqual(wrist.told(.end).map(\.save), [true])
    }

    func testTheWatchsHeartFillsALogAlreadySaved() async throws {
        let wrist = WristStandIn()
        let (host, journal) = await host(wrist)
        let before = Set(journal.sessionLogs.map(\.id))
        try host.start(plan(), ref: nil, from: .phone)
        try await until("the Watch records") { host.recorder == .watch }
        try await oneSet(host)
        clock.pass(600)
        await host.end(save: true)
        try await until("the log is saved") { journal.sessionLogs.count == before.count + 1 }
        XCTAssertNil(journal.sessionLogs.first { !before.contains($0.id) }?.heart)
        let begin = try XCTUnwrap(wrist.told(.begin).first)
        let t0 = clock.now.timeIntervalSince1970 - 600
        wrist.say(.ended, at: clock.now) {
            $0.st = "ended"
            $0.by = "phone"
            $0.id = begin.id
            $0.t0 = t0
            $0.secs = 600
            $0.avg = 117
            $0.peak = 149
            $0.save = true
        }
        try await until("its heart is filled in") {
            journal.sessionLogs.first { !before.contains($0.id) }?.heart?.maxBpm == 149
        }
        XCTAssertEqual(journal.sessionLogs.count, before.count + 1)
    }

    // MARK: Said once, meant once

    func testASessionThatFinishesByItselfIsSaved() async throws {
        let wrist = WristStandIn()
        let (host, journal) = await host(wrist)
        let before = journal.sessionLogs.count
        try host.start(plan(), ref: nil, from: .phone)
        try await until("the Watch records") { host.recorder == .watch }
        for _ in 0..<200 where host.run?.finished == false {
            clock.pass(30)
            if host.run?.phase == .waiting, let set = host.run?.draft(host.run?.step ?? 0) { host.apply(.setDone(set)) } else { host.apply(.next) }
        }
        try await until("the log is saved and the session is over") { host.run == nil && journal.sessionLogs.count == before + 1 }
        try await until("and the Watch's workout with it") { wrist.told(.end).map(\.save) == [true] }
        XCTAssertEqual(journal.sessionLogs.last?.outcome, .done)
    }

    func testAPauseMadeOnThePhoneStays() async throws {
        let wrist = WristStandIn(.silent)
        let (host, _) = await host(wrist)
        try host.start(plan(), ref: nil, from: .phone)
        try await until("the Watch is asked") { !wrist.told(.begin).isEmpty }
        host.apply(.pause)
        wrist.running(try XCTUnwrap(wrist.told(.begin).first))
        try await until("the Watch that came up is paused") { wrist.told(.command).last?.command == .pause }
        XCTAssertEqual(host.run?.paused, true)
        // A reading on its way when Pause was tapped.
        wrist.say(.vitals, at: clock.now) {
            $0.bpm = 120
            $0.st = "running"
        }
        try await settle()
        XCTAssertEqual(host.run?.paused, true)
        await host.end(save: false)
    }

    func testTheHealthQuestionUsesUpNoneOfTheWatchsTime() async throws {
        let wrist = WristStandIn()
        let (host, _) = await host(wrist)
        phone.ask(true)
        try host.start(plan(), ref: nil, from: .phone)
        try await until("the clock waits for the answer") { host.run?.paused == true }
        XCTAssertTrue(wrist.told(.begin).isEmpty, "the Watch is asked only after it")
        phone.ask(false)
        try await until("the Watch records and the clock goes on") { host.recorder == .watch && host.run?.paused == false }
        await host.end(save: false)
    }

    func testASystemServiceThatNeverAnswersDoesNotStopTheRecording() async throws {
        let wrist = WristStandIn()
        let (host, _) = await host(wrist)
        host.answerWait = .milliseconds(50)
        phone.silence()
        try host.start(plan(), ref: nil, from: .phone)
        try await until("the Watch records all the same") { host.recorder == .watch }
        await host.end(save: false)
    }

    func testEndingBeforeTheWatchHasJoinedEndsItWhenItDoes() async throws {
        let wrist = WristStandIn(.silent)
        let (host, journal) = await host(wrist)
        let before = journal.sessionLogs.count
        try host.start(plan(), ref: nil, from: .phone)
        try await until("the Watch is asked") { !wrist.told(.begin).isEmpty }
        await host.end(save: false)
        try await settle()
        let told = wrist.told(.end).count
        wrist.running(try XCTUnwrap(wrist.told(.begin).first))
        try await until("the workout is ended") { wrist.told(.end).count > told }
        XCTAssertEqual(wrist.told(.end).last?.save, false)
        XCTAssertNil(host.run)
        XCTAssertEqual(journal.sessionLogs.count, before)
    }

    func testADiscardedWristSessionStaysGone() async throws {
        let wrist = WristStandIn()
        let (host, journal) = await host(wrist)
        let session = try XCTUnwrap(journal.scheduled(count: 7).first)
        clock.pass(session.at.timeIntervalSince(clock.now))
        let t0 = clock.now.timeIntervalSince1970
        let running: (inout LiveMessage) -> Void = {
            $0.st = "running"
            $0.by = "watch"
            $0.id = session.wireID
            $0.t0 = t0
        }
        wrist.say(.state, at: clock.now, running)
        try await until("the phone follows") { host.run != nil }
        let before = journal.sessionLogs.count
        clock.pass(120)
        await host.end(save: false)
        wrist.say(.vitals, at: clock.now) {
            running(&$0)
            $0.bpm = 121
        }
        try await settle()
        XCTAssertNil(host.run)
        wrist.say(.ended, at: clock.now) {
            running(&$0)
            $0.st = "ended"
            $0.save = false
            $0.secs = 120
        }
        try await settle()
        XCTAssertEqual(journal.sessionLogs.count, before)
    }

    func testTheStopScreenGoesOnceTheStopIsDealtWith() async throws {
        let wrist = WristStandIn()
        let (host, _) = await host(wrist)
        // Intervals have a cool-down to go on to; a strength session ends there instead.
        try host.start(plan(.intervals), ref: nil, from: .phone)
        try await until("the Watch records") { host.recorder == .watch }
        clock.pass(60)
        wrist.say(.stop, at: clock.now) { $0.bpm = 188 }
        try await until("the device has decided") { host.run?.breach?.stage == .verdict }
        XCTAssertTrue(wrist.told(.clear).isEmpty, "it stays until someone answers it")
        wrist.say(.command, at: clock.now) { $0.c = LiveMessage.Command.resume.rawValue }
        try await until("the wrist's Stop screen is taken down") { !wrist.told(.clear).isEmpty }
        XCTAssertNil(host.run?.breach)
        await host.end(save: false)
    }

    /// The Watch keeps the end of each workout and says it again until it hears that it is logged.
    func testAnEndIsAnsweredOnlyOnceItsLogIsSafe() async throws {
        let wrist = WristStandIn()
        let (host, journal) = await host(wrist)
        let session = try XCTUnwrap(journal.scheduled(count: 7).first)
        clock.pass(session.at.timeIntervalSince(clock.now) + 3600)
        let end = wristEnd(session, minutes: 40, before: clock.now)
        func say(_ uid: String) {
            wrist.say(.ended, at: clock.now) {
                end(&$0)
                $0.run = "wrist-run"
                $0.uid = uid
            }
        }
        say("someone-else")
        await store?.fill(true)
        say(journal.uid)
        try await settle()
        XCTAssertTrue(wrist.told(.logged).isEmpty)
        await store?.fill(false)
        say(journal.uid)
        try await until("the log is written and the Watch told") { wrist.told(.logged).map(\.run) == ["wrist-run"] }
        try await until("under the workout's own name") { journal.sessionLogs.contains { $0.id == "wrist-run" } }
        XCTAssertNil(host.run)
    }

    /// A second tap before the next step had reached the wrist is about a set already logged.
    func testDoneTappedTwiceOnTheWristLogsOneSet() async throws {
        let wrist = WristStandIn()
        let (host, _) = await host(wrist)
        try host.start(plan(), ref: nil, from: .phone)
        try await until("the Watch records") { host.recorder == .watch }
        try await toTheFirstSet(host) { host.apply(.next) }
        let shown = "\(host.run?.step ?? 0).0"
        for _ in 0..<2 {
            wrist.say(.command, at: clock.now) {
                $0.c = "done"
                $0.s = shown
            }
        }
        try await until("the set is logged") { host.run?.sets.count == 1 }
        try await settle()
        XCTAssertEqual(host.run?.current?.kind, .rest)
        await host.end(save: false)
    }

    /// iOS killed the app mid-session: the next launch, woken by the Watch's word of the end, writes the log.
    func testASessionOutlivesThePhoneAppAndEndsOnTheWrist() async throws {
        let files = FileManager.default.temporaryDirectory.appending(path: suite)
        defer { try? FileManager.default.removeItem(at: files) }
        let wrist = WristStandIn()
        let first = await openJournal(files: files)
        let host = SessionHost(defaults: defaults)
        attach(host, first, wrist)
        try host.start(plan(), ref: nil, from: .phone)
        try await until("the Watch records") { host.recorder == .watch }
        try await oneSet(host)
        let run = try XCTUnwrap(host.run?.id)

        let again = WristStandIn()
        let next = await openJournal(files: files)
        let before = next.sessionLogs.count
        let relaunched = SessionHost(defaults: defaults)
        attach(relaunched, next, again)
        XCTAssertEqual(relaunched.run?.sets.count, 1)
        XCTAssertEqual(relaunched.recorder, .watch)
        clock.pass(900)
        again.say(.ended, at: clock.now) {
            $0.st = "ended"
            $0.by = "phone"
            $0.run = run
            $0.secs = 900
            $0.avg = 125
            $0.peak = 150
        }
        try await until("the log is written") { next.sessionLogs.count == before + 1 && relaunched.run == nil }
        try await until("with the Watch's heart for all of it") { next.sessionLogs.first { $0.id == run }?.heart?.minutes == 15 }
        XCTAssertEqual(phone.started, 0)
        XCTAssertNil(next.deviceFile(.sessionRun)?.read())
        withExtendedLifetime(first) {}
    }
}
