import ActivityKit
import Actions
import Engine
import Foundation
import Store
import UIKit
import Wire

/// What a run's changes do outside the engine: the sealed device file `session-run` written before a tap returns, the
/// sounds and words at each step, the Lock Screen player, the alerts while the app sleeps, and the log at the end.
/// `SessionHost` owns the one of these.
@MainActor final class SessionRuntime {
    /// Heart readings arrive every few seconds; the file takes them at most this often.
    static let heartWriteGap: TimeInterval = 30
    /// The Watch taps and the voice speaks this long before a timed step ends, on steps long enough to need it; the
    /// Watch keeps the same two numbers (`TrainTaps`).
    static let warnBefore: TimeInterval = 5
    static let warnMinimum = 15

    var notifier: any Notifying = PreviewNotifier()
    private var tape: RunTape?
    private var lastWrite = Date.distantPast
    private var ticker: Task<Void, Never>?
    private var sentCue: TrainCue?
    private var activityShown: SessionActivityState?
    /// The step or the move inside it that the Lock Screen and the alerts were last told of.
    private var told: String?
    private let sounds = StepSounds()
    /// When the run was last seen to move: a longer gap than the ticker's is the app catching up after sleep.
    private var seenAt: Date?
    private var alerts: SessionAlerts?
    /// The last countdown second sounded.
    private var ticked: String?

    /// The run its device file holds, replayed by the wall clock; nil when there is none or it will not read.
    func resume(_ journal: JournalModel) -> (run: SessionRun, by: SessionRecorder)? {
        guard let file = journal.deviceFile(.sessionRun), let stored = file.read(RunTape.self) else { return nil }
        guard let run = stored.replay() else {
            file.delete()
            return nil
        }
        tape = stored
        alerts = SessionAlerts(notifier)
        tell(run, at: journal.clock())
        return (run, stored.by.flatMap(SessionRecorder.init) ?? .none)
    }

    /// Kept with the run, so a relaunch knows whether to record it here.
    func recorded(by recorder: SessionRecorder, _ journal: JournalModel?) {
        guard tape != nil, tape?.by != recorder.rawValue, let journal else { return }
        tape?.by = recorder.rawValue
        write(journal)
    }

    func started(_ run: SessionRun, journal: JournalModel) {
        tape = RunTape(run)
        sentCue = nil
        activityShown = nil
        alerts = SessionAlerts(notifier)
        write(journal)
        let now = journal.clock()
        seenAt = now
        if let cue = run.cue(at: now) { sounds.play(cue.s, .now, cue.now) }
        tell(run, at: now)
    }

    /// `op` nil: the clock moved the run on by itself, which a replay works out again.
    func changed(from before: SessionRun, to run: SessionRun, by op: SessionOp?, at now: Date, journal: JournalModel) {
        defer { seenAt = now }
        if let op {
            tape?.ops.append(TapeOp(op, at: now))
            if case .heart = op, now.timeIntervalSince(lastWrite) < Self.heartWriteGap {} else { write(journal) }
        }
        guard before.step != run.step || before.phase != run.phase || before.paused != run.paused || before.breach != run.breach
        else { return }
        if run.breach != nil, before.breach == nil {
            sounds.alarm()
            buzz(.heavy, at: now)
        } else if run.step != before.step || run.phase != before.phase {
            buzz(.heavy, at: now)
            // A new step has its own sound; the end of a get-ready has this.
            if run.step == before.step, awake(now) { sounds.tick(twice: true) }
        }
        if run.finished, !before.finished { sounds.play("end", .now, "Session done") }
        tell(run, at: now)
    }

    /// A move that ends inside a step, as a warm-up's do, changes nothing in the run, only what its clock shows.
    func moved(_ run: SessionRun, at now: Date) {
        defer { seenAt = now }
        guard let shown = run.cue(at: now)?.s, shown != told else { return }
        if run.breach == nil { buzz(.medium, at: now) }
        tell(run, at: now)
    }

    /// False as the app catches up with what passed while it slept, which is not announced again.
    private func awake(_ now: Date) -> Bool { seenAt.map { now.timeIntervalSince($0) < 3 } ?? false }

    /// Felt only with the app in front, as iOS allows.
    private func buzz(_ style: UIImpactFeedbackGenerator.FeedbackStyle, at now: Date) {
        if awake(now) { UIImpactFeedbackGenerator(style: style).impactOccurred() }
    }

    /// The heart rate came into the step's range.
    func reached() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }

    private func tell(_ run: SessionRun, at now: Date) {
        told = run.cue(at: now)?.s
        showActivity(run, at: now)
        alerts?.follow(run, at: now)
    }

    /// Runs `beat` at each change the clock makes and at least once a second, while a session is held.
    func tick(_ beat: @escaping @MainActor () -> Date?) {
        ticker?.cancel()
        ticker = Task { @MainActor in
            var next: Date?
            while !Task.isCancelled {
                let wait = next.map { min(1, max(0.05, $0.timeIntervalSinceNow)) } ?? 1
                try? await Task.sleep(for: .seconds(wait))
                guard !Task.isCancelled else { return }
                next = beat()
            }
        }
    }

    /// The step under way is sounded as it begins and a few seconds before it ends.
    func sound(_ run: SessionRun, at now: Date) {
        let tick = run.ticking(at: now).map { "\(run.step).\(run.phase.rawValue).\($0)" }
        if tick != ticked, tick != nil {
            sounds.tick()
            UISelectionFeedbackGenerator().selectionChanged()
        }
        ticked = tick
        guard !run.paused, !run.finished, run.breach == nil, let cue = run.cue(at: now) else { return }
        sounds.play(cue.s, .now, cue.now)
        guard let end = cue.ends, let total = cue.total, Int(total) >= Self.warnMinimum, run.phase == .running else { return }
        let left = end - now.timeIntervalSince1970
        guard left > 0, left <= Self.warnBefore else { return }
        sounds.play(cue.s, .soon, cue.ahead?.first?.soon ?? (cue.next == nil && cue.more != true ? "Nearly done" : nil))
    }

    /// The coach's words, aloud while spoken cues are on.
    func speak(_ words: String) { sounds.play("coach \(words)", .now, words) }

    /// The Watch moved to a step by itself while this phone slept, and asks for its sound.
    func say(_ step: String?, _ word: String?, run: SessionRun, at now: Date) {
        guard let step, let word = word.flatMap(StepSounds.Word.init), let cue = run.cue(at: now) else { return }
        let ahead = cue.ahead ?? []
        if cue.s == step {
            sounds.play(step, word, word == .now ? cue.now : ahead.first?.soon)
        } else if let i = ahead.firstIndex(where: { $0.s == step }) {
            sounds.play(step, word, word == .now ? ahead[i].now : ahead.dropFirst(i + 1).first?.soon)
        }
    }

    /// What the Watch is told as a session starts.
    func beginning(_ run: SessionRun, _ journal: JournalModel) -> LiveMessage {
        let stop = run.hrMax.flatMap { Bounds.stopBpm(run.plan, hrMax: $0, pregnant: run.pregnant, hrMeds: run.hrMeds) }
        return .begin(
            id: run.wireID, run: run.id, title: run.plan.title, kind: run.plan.kind.rawValue, activity: journal.sessionPerson.cardio,
            ceiling: stop.map { Int32($0) }, max: run.hrMax.map { Int32($0) })
    }

    /// The cue for where the run is, or nil when the Watch already shows it.
    func newCue(_ run: SessionRun?, at now: Date) -> TrainCue? {
        guard var cue = run?.cue(at: now) else { return nil }
        cue.taps = StepSounds.tapsOn ? nil : false
        guard !cue.shows(sameAs: sentCue) else { return nil }
        sentCue = cue
        return cue
    }

    /// The next cue goes to the Watch whatever it was last told: another workout session may be holding it now.
    func forgetCue() { sentCue = nil }

    /// True once the run's log is in the journal, now or from an earlier try.
    func save(_ run: SessionRun, _ journal: JournalModel) async -> Bool {
        guard let log = run.log(outcome: run.outcome, at: journal.clock(), zone: journal.timeZone) else { return false }
        return await write(log, journal)
    }

    func write(_ log: SessionLog, _ journal: JournalModel) async -> Bool {
        switch await journal.run(SessionEnd.self, .init(log), via: .sheet)?.outcome {
        case .applied: true
        case .refused(let codes): codes.contains(.already)
        case .needsConfirm, nil: false
        }
    }

    /// The session is over, its log saved or not wanted: its file goes at once, and then everything that showed it.
    func closed(_ journal: JournalModel?) -> Task<Void, Never> {
        ticker?.cancel()
        ticker = nil
        tape = nil
        sentCue = nil
        activityShown = nil
        seenAt = nil
        journal?.deviceFile(.sessionRun)?.delete()
        let alerts = alerts
        self.alerts = nil
        return Task {
            await alerts?.stop()
            await Self.endActivities()
        }
    }

    // MARK: Inside

    private func write(_ journal: JournalModel) {
        guard let tape else { return }
        journal.deviceFile(.sessionRun)?.write(tape)
        lastWrite = journal.clock()
    }

    private func showActivity(_ run: SessionRun, at now: Date) {
        guard let state = Self.activityState(run, at: now), state != activityShown else { return }
        activityShown = state
        // Past its step's end with no word from the app, the Lock Screen shows what comes next.
        let stale = state.paused ? nil : state.endsAtMs.map { Date(timeIntervalSince1970: Double($0) / 1000) }
        let content = ActivityContent(state: state, staleDate: stale)
        if Activity<SessionActivityAttributes>.activities.isEmpty {
            guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
            // Refused while the app is in the background: the next step asks again.
            guard (try? Activity.request(attributes: SessionActivityAttributes(sessionID: run.id), content: content)) != nil else {
                activityShown = nil
                return
            }
        } else {
            Task.detached {
                for a in Activity<SessionActivityAttributes>.activities { await a.update(content) }
            }
        }
    }

    nonisolated static func endActivities() async {
        for a in Activity<SessionActivityAttributes>.activities { await a.end(nil, dismissalPolicy: .immediate) }
    }

    static func activityState(_ run: SessionRun, at now: Date) -> SessionActivityState? {
        guard let cue = run.cue(at: now) else { return nil }
        let set = cue.set.flatMap { n in cue.sets.map { "Set \(n) of \($0)" } }
        let detail = [set, cue.label].compactMap { $0 }.joined(separator: " \u{00B7} ")
        return SessionActivityState(
            title: run.plan.title, step: cue.title, stepIndex: Int32(run.step), steps: Int32(run.steps.count),
            endsAtMs: cue.ends.map { Int64($0 * 1000) }, paused: run.paused,
            secondsLeft: run.paused ? run.remaining(at: now).map { Int32($0.rounded(.up)) } : nil, detail: detail.isEmpty ? nil : detail, next: cue.next)
    }
}

/// The step changes the clock will make while the app sleeps, as notifications: set as it leaves the screen, taken back
/// when it returns. Each comes a moment after its change, so an app still awake sounds the step and withdraws it first.
@MainActor final class SessionAlerts {
    static let ahead: TimeInterval = 15 * 60
    static let most = 12
    static let late: TimeInterval = 2
    /// How long past the last step's planned end "Still going?" comes.
    static let stillGoing: TimeInterval = 30 * 60
    private static let ids = (0..<most).map { "session-step.\($0)" }
    private static let stillGoingID = "session-step.still-going"

    private let notifier: any Notifying
    private var away = false
    private var run: SessionRun?
    private var watchers: [NSObjectProtocol] = []

    init(_ notifier: any Notifying) {
        self.notifier = notifier
        let center = NotificationCenter.default
        watchers = [
            center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.left() }
            },
            center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.returned() }
            },
        ]
    }

    /// On a Watch the wrist is tapped instead; it silences these if they reach it.
    func follow(_ run: SessionRun, at now: Date) {
        self.run = run
        if away { set(at: now) }
    }

    func stop() async {
        watchers.forEach(NotificationCenter.default.removeObserver)
        watchers = []
        run = nil
        await notifier.cancel(ids: Self.ids + [Self.stillGoingID])
    }

    private func left() {
        away = true
        set(at: Date())
    }

    private func returned() {
        away = false
        Task { [notifier] in await notifier.cancel(ids: Self.ids + [Self.stillGoingID]) }
    }

    private func set(at now: Date) {
        let planned = run.map { Self.planned($0, at: now) } ?? []
        Task { [notifier] in
            await notifier.cancel(ids: Self.ids + [Self.stillGoingID])
            for alert in planned { await notifier.schedule(alert) }
        }
    }

    static func planned(_ run: SessionRun, at now: Date) -> [PlannedNotification] {
        guard !run.paused, !run.finished, run.breach == nil, let cue = run.cue(at: now), var at = cue.ends else { return [] }
        at += Double(cue.hold ?? 0)
        var out: [PlannedNotification] = []
        for (i, step) in (cue.ahead ?? []).prefix(most).enumerated() {
            guard at - now.timeIntervalSince1970 <= ahead else { return out }
            out.append(
                PlannedNotification(
                    id: ids[i], kind: .sessionStep, fireAt: Date(timeIntervalSince1970: at + late), title: step.title,
                    body: step.label ?? ""))
            guard let secs = step.secs else { return out }
            at += Double(secs) + Double(step.lead ?? 0)
        }
        if cue.more != true {
            out.append(
                PlannedNotification(
                    id: stillGoingID, kind: .sessionStep, fireAt: Date(timeIntervalSince1970: at + stillGoing),
                    title: "Still going?", body: "Finish in Penchant when you stop."))
        }
        return out
    }
}

/// The run as its device file keeps it: what started it and every op since, replayed through the engine at launch.
/// `SessionRun` has no stored form, so the plan travels as its snapshot.
struct RunTape: Codable, Equatable {
    var id: String
    var ref: String?
    var snapshot: String
    var startedAtMs: Int64
    var hrMax: Int?
    var pregnant: Bool?
    var hrMeds: Bool?
    var inPounds: Bool?
    var last: [String: LastDone]?
    var loads: [String: [Double]]?
    var makesUp: String?
    var ops: [TapeOp] = []
    /// The `SessionRecorder` the session had last.
    var by: String?

    init?(_ run: SessionRun) {
        guard let snap = snapshotOf(run.plan) else { return nil }
        id = run.id
        ref = run.ref?.description
        snapshot = String(decoding: JSON.encode(snap.json), as: UTF8.self)
        startedAtMs = Int64(run.startedAt.timeIntervalSince1970 * 1000)
        hrMax = run.hrMax
        pregnant = run.pregnant
        hrMeds = run.hrMeds
        inPounds = run.inPounds
        last = run.lastDone
        loads = Dictionary(uniqueKeysWithValues: run.loads.map { ($0.key.rawValue, $0.value) })
        makesUp = run.makesUp
    }

    func replay() -> SessionRun? {
        guard let value = try? JSON.decode(Data(snapshot.utf8)), let snap = SessionSnapshot.read(value) else {
            return nil
        }
        var run = SessionRun(
            id: id, ref: SessionRef.parse(ref.map(JSONValue.string)), plan: planFromSnapshot(snap),
            startedAt: Date(timeIntervalSince1970: Double(startedAtMs) / 1000), hrMax: hrMax, pregnant: pregnant ?? false,
            hrMeds: hrMeds ?? false, lastDone: last ?? [:], inPounds: inPounds ?? false,
            loads: Dictionary(uniqueKeysWithValues: (loads ?? [:]).compactMap { k, v in LoadKind(rawValue: k).map { ($0, v) } }))
        run.makesUp = makesUp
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
    /// A revised plan's snapshot.
    var plan: String?
    /// The player step a fill or a strike is about.
    var slot: Int?
    var why: String?
    var edited: Bool?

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
        case .fill(let i, let s):
            k = "fill"
            slot = i
            step = s.step
            reps = s.reps
            kg = s.kg
        case .strike(let i):
            k = "strike"
            slot = i
        case .decide(let v, let words, let rest, let changed):
            k = "decide"
            verdict = v.rawValue
            why = words
            secs = rest
            edited = changed
        case .noAnswer: k = "noAnswer"
        case .act: k = "act"
        case .keepNumber: k = "keep"
        case .heart(let b):
            k = "heart"
            bpm = b
        case .watchStop(let b):
            k = "watchStop"
            bpm = b
        case .heartEnded(let avg, let peak):
            k = "heartEnded"
            bpm = avg
            reps = peak
        case .coach(let reach):
            k = "coach"
            why = reach.rawValue
        case .revise(let next):
            k = "revise"
            plan = snapshotOf(next).map { String(decoding: JSON.encode($0.json), as: UTF8.self) }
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
        case "fill": if let slot, let step { .fill(at: slot, SetLog(step: step, reps: reps, kg: kg)) } else { nil }
        case "strike": slot.map { .strike(at: $0) }
        case "decide":
            verdict.flatMap(BreachVerdict.init(rawValue:)).map { .decide($0, why: why ?? "", restSeconds: secs, edited: edited ?? false) }
        case "noAnswer": .noAnswer
        case "act": .act
        case "keep": .keepNumber
        case "heart": bpm.map { .heart(bpm: $0) }
        case "watchStop": bpm.map { .watchStop(bpm: $0) }
        case "heartEnded": .heartEnded(avg: bpm, peak: reps)
        case "coach": .coach(why.flatMap(CoachReach.init) ?? .closed)
        case "revise":
            plan.flatMap { try? JSON.decode(Data($0.utf8)) }.flatMap(SessionSnapshot.read).map { .revise(planFromSnapshot($0)) }
        default: nil
        }
    }
}
