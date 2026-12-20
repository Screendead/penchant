import ActivityKit
import Engine
import Foundation
import Actions
import Store
import Wire

/// What a run's changes do outside the engine: the sealed device file `session-run` written before a tap returns,
/// the Watch's cue, the Lock Screen player, the iPhone workout with no Watch, and the log saved at the end.
/// `SessionHost` calls these and nothing else does.
@MainActor enum SessionRuntime {
    static let fileName = "session-run"
    /// Heart readings arrive every few seconds; the file takes them at most this often.
    static let heartWriteGap: TimeInterval = 30

    private static weak var host: SessionHost?
    private static var tape: RunTape?
    private static var last: SessionRun?
    private static var lastWrite = Date.distantPast
    private static var ticker: Task<Void, Never>?

    static func resume(_ host: SessionHost, journal: JournalModel) {
        self.host = host
        guard host.run == nil, let file = journal.deviceFile(fileName), let stored = file.read(RunTape.self) else {
            return
        }
        guard let run = stored.replay() else {
            file.delete()
            return
        }
        tape = stored
        last = run
        host.hold(run)
        startTicking(journal)
    }

    static func started(
        _ run: SessionRun, from source: SessionStartSource, journal: JournalModel, workouts: any WorkoutRunning,
        watch: any WatchWorkoutLinking
    ) {
        tape = RunTape(run)
        last = run
        write(journal)
        startTicking(journal)
        let begin = LiveMessage.begin(
            id: run.id, title: run.plan.title, kind: run.plan.kind.rawValue, ceiling: run.plan.hrStop.map { Int32($0) },
            max: nil)
        let cue = run.cue(at: journal.clock())
        Task {
            _ = await watch.send(begin)
            if let cue { _ = await watch.send(.cue(cue)) }
        }
        startActivity(run, at: journal.clock())
    }

    static func changed(_ run: SessionRun, by op: SessionOp, journal: JournalModel, watch: any WatchWorkoutLinking) {
        let before = last
        last = run
        let now = journal.clock()
        let tick = op == .resume && before?.paused == false
        if !tick {
            tape?.ops.append(TapeOp(op, at: now))
            if case .heart = op, now.timeIntervalSince(lastWrite) < heartWriteGap {} else { write(journal) }
        }
        guard !tick || moved(before, run) else { return }
        if let cue = run.cue(at: now) { Task { _ = await watch.send(.cue(cue)) } }
        updateActivity(run, at: now)
    }

    /// True when the log was saved. A run with nothing worth saving leaves no log, and its workout is discarded.
    @discardableResult static func ended(
        _ run: SessionRun, save: Bool, journal: JournalModel, workouts: any WorkoutRunning,
        watch: any WatchWorkoutLinking
    ) async -> Bool {
        ticker?.cancel()
        ticker = nil
        let now = journal.clock()
        let log = save ? run.log(outcome: run.outcome, at: now, zone: .current) : nil
        var saved = false
        if let log { saved = await journal.run(SessionEnd.self, .init(log), via: .sheet)?.outcome == .applied }
        var end = LiveMessage(.end)
        end.id = run.id
        end.save = log != nil
        _ = await watch.send(end)
        await workouts.end(save: log != nil)
        await endActivities()
        journal.deviceFile(fileName)?.delete()
        tape = nil
        last = nil
        return saved
    }

    // MARK: Inside

    private static func moved(_ a: SessionRun?, _ b: SessionRun) -> Bool {
        guard let a else { return true }
        return a.step != b.step || a.phase != b.phase || a.paused != b.paused || a.breach != b.breach
    }

    private static func write(_ journal: JournalModel) {
        guard let tape else { return }
        journal.deviceFile(fileName)?.write(tape)
        lastWrite = journal.clock()
    }

    /// Timers and the coach's wait move only when the run is ticked; `.resume` on a running run is a tick.
    private static func startTicking(_ journal: JournalModel) {
        ticker?.cancel()
        ticker = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let host, let run = host.run, !run.finished || run.breach != nil else { continue }
                if !run.paused || run.breach != nil { host.apply(.resume) }
            }
        }
    }

    private static func startActivity(_ run: SessionRun, at now: Date) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled, let state = activityState(run, at: now) else { return }
        _ = try? Activity.request(
            attributes: SessionActivityAttributes(sessionID: run.id),
            content: .init(state: state, staleDate: nil))
    }

    private static func updateActivity(_ run: SessionRun, at now: Date) {
        guard let state = activityState(run, at: now) else { return }
        Task.detached {
            for a in Activity<SessionActivityAttributes>.activities { await a.update(.init(state: state, staleDate: nil)) }
        }
    }

    nonisolated private static func endActivities() async {
        for a in Activity<SessionActivityAttributes>.activities { await a.end(nil, dismissalPolicy: .immediate) }
    }

    static func activityState(_ run: SessionRun, at now: Date) -> SessionActivityState? {
        guard let cue = run.cue(at: now) else { return nil }
        return SessionActivityState(
            title: run.plan.title, step: cue.title, stepIndex: Int32(run.step), steps: Int32(run.steps.count),
            endsAtMs: cue.ends.map { Int64($0 * 1000) }, paused: run.paused)
    }
}

/// The run as its device file keeps it: what started it and every op since, replayed through the engine at launch.
/// `SessionRun` has no stored form, so the plan travels as its snapshot.
struct RunTape: Codable, Equatable {
    var id: String
    var ref: String?
    var snapshot: String
    var startedAtMs: Int64
    var ops: [TapeOp] = []

    init?(_ run: SessionRun) {
        guard let snap = snapshotOf(run.plan) else { return nil }
        id = run.id
        ref = run.ref?.description
        snapshot = String(decoding: JSON.encode(snap.json), as: UTF8.self)
        startedAtMs = Int64(run.startedAt.timeIntervalSince1970 * 1000)
    }

    func replay() -> SessionRun? {
        guard let value = try? JSON.decode(Data(snapshot.utf8)), let snap = SessionSnapshot.read(value) else {
            return nil
        }
        var run = SessionRun(
            id: id, ref: SessionRef.parse(ref.map(JSONValue.string)), plan: planFromSnapshot(snap),
            startedAt: Date(timeIntervalSince1970: Double(startedAtMs) / 1000))
        for op in ops { if let o = op.op { run.apply(o, at: op.at) } }
        return run
    }
}

struct TapeOp: Codable, Equatable {
    var k: String
    var atMs: Int64
    var bpm: Int?
    var step: Int?
    var reps: Int?
    var kg: Double?
    var secs: Int?
    var verdict: String?

    var at: Date { Date(timeIntervalSince1970: Double(atMs) / 1000) }

    init(_ op: SessionOp, at: Date) {
        atMs = Int64(at.timeIntervalSince1970 * 1000)
        switch op {
        case .pause: k = "pause"
        case .resume: k = "resume"
        case .next: k = "next"
        case .previous: k = "previous"
        case .addRest: k = "addRest"
        case .end: k = "end"
        case .setDone(let s):
            k = "set"
            step = s.step
            reps = s.reps
            kg = s.kg
            secs = s.seconds
        case .decide(let v, let rest):
            k = "decide"
            verdict = v.rawValue
            secs = rest
        case .heart(let b):
            k = "heart"
            bpm = b
        case .watchStop(let b):
            k = "watchStop"
            bpm = b
        }
    }

    var op: SessionOp? {
        switch k {
        case "pause": .pause
        case "resume": .resume
        case "next": .next
        case "previous": .previous
        case "addRest": .addRest
        case "end": .end
        case "set": step.map { .setDone(SetLog(step: $0, reps: reps, kg: kg, seconds: secs)) }
        case "decide": verdict.flatMap(BreachVerdict.init(rawValue:)).map { .decide($0, restSeconds: secs) }
        case "heart": bpm.map { .heart(bpm: $0) }
        case "watchStop": bpm.map { .watchStop(bpm: $0) }
        default: nil
        }
    }
}
