import Engine
import Foundation
import Observation
import Store
import Wire

enum SessionStartSource: String, Sendable { case phone, watch, coach, intent }

enum SessionStartRefusal: Error, Equatable, Sendable {
    /// One session at a time.
    case running
}

/// What records the workout and reads the heart.
enum SessionRecorder: Equatable, Sendable {
    /// The Watch was asked and has not answered yet.
    case asking
    case watch, phone
    /// Nothing: no Watch answered and Health is not allowed here. The session still runs and is logged.
    case none
}

/// The running session, one per app process. Screens only observe it: dismissing, replacing or popping the player
/// does nothing to the run. Only `end` stops it.
@MainActor @Observable final class SessionHost {
    private(set) var run: SessionRun? {
        didSet { if (run == nil) != (oldValue == nil) { journal?.inSession = run != nil } }
    }
    private(set) var recorder: SessionRecorder = .none
    /// The id of the log the wrist's End just saved, for the player to go on to its feedback.
    private(set) var endedOnWrist: String?
    /// What the coach said about the last bound that broke, for the player to show; nil once the session has moved on.
    private(set) var coachSays: String?
    /// Who is asked when a bound breaks; nil with no conversation open.
    @ObservationIgnored weak var coach: (any SessionCoaching)?
    /// Set while delete account runs: a session ended from the Watch or the Live Activity must not write a log
    /// after its collection was swept.
    @ObservationIgnored var refusesSaves = false
    @ObservationIgnored private weak var journal: JournalModel?
    @ObservationIgnored private var workouts: any WorkoutRunning = PreviewWorkouts()
    @ObservationIgnored private var watch: any WatchWorkoutLinking = PreviewWatchWorkouts()
    @ObservationIgnored private var watchPresent: @Sendable () async -> Bool = { false }
    @ObservationIgnored private let runtime = SessionRuntime()
    /// One listener for the life of the process: the link's stream ends with the task that reads it.
    @ObservationIgnored private var listening: Task<Void, Never>?
    @ObservationIgnored private var publishing: Task<Void, Never>?
    @ObservationIgnored private var recording: Task<Void, Never>?
    /// The last session's workout closing, which the next one's waits for.
    @ObservationIgnored private(set) var closing: Task<Void, Never>?
    /// A session the wrist started before the journal could say what it is.
    @ObservationIgnored private var waiting: LiveMessage?
    @ObservationIgnored private var lastAt = Date.distantPast

    /// Called each time a journal opens; a run found in the sealed device file `session-run` with no end resumes.
    func attach(
        _ journal: JournalModel, workouts: any WorkoutRunning, watch: any WatchWorkoutLinking, notifier: any Notifying,
        watchPresent: @escaping @Sendable () async -> Bool = { false }
    ) {
        self.journal = journal
        journal.inSession = run != nil
        refusesSaves = false
        self.workouts = workouts
        self.watch = watch
        self.watchPresent = watchPresent
        runtime.notifier = notifier
        if run == nil, let resumed = runtime.resume(journal) {
            run = resumed
            runtime.tick { [weak self] in self?.beat() }
            findCoach()
            // Whoever was recording says so with its next word; a workout this phone held is asked for.
            Task { if await workouts.recovered() == resumed.id { record(resumed) } }
        }
        if listening == nil {
            listening = Task { [weak self] in
                for await message in watch.messages() { await self?.hear(message) }
            }
        }
        keepPublished(journal)
    }

    func start(_ plan: SessionPlan, ref: SessionRef?, from source: SessionStartSource) throws(SessionStartRefusal) {
        guard let journal else { throw .running }
        try begin(plan, ref: ref, at: journal.clock())
        guard let run else { return }
        recorder = .asking
        Task {
            if await watchPresent(), await watch.send(runtime.beginning(run, journal)) {
                guard self.run?.id == run.id else { return }
                if recorder == .asking { recorder = .watch }
                sendCue()
            } else if self.run?.id == run.id, recorder == .asking {
                record(run)
            }
        }
    }

    func apply(_ op: SessionOp) { apply(op, at: journal?.clock() ?? Date()) }

    private func apply(_ op: SessionOp, at: Date) {
        guard var current = run, let journal else { return }
        let before = current
        let now = max(at, lastAt)
        lastAt = now
        current.apply(op, at: now)
        run = current
        runtime.changed(from: before, to: current, by: op, at: now, journal: journal)
        follow(from: before, to: current)
        if current.step != before.step { coachSays = nil }
        consult(from: before, to: current)
    }

    // MARK: The coach

    /// Whether a coach can be asked, learnt before a bound breaks: a breach holds the session only for one that can.
    private func findCoach() {
        guard let id = run?.id, let coach else { return }
        Task {
            for await open in coach.reachable() {
                guard run?.id == id else { return }
                if run?.coachReachable != open { apply(.coach(reachable: open)) }
            }
        }
    }

    /// A bound has just broken and the session is held for the coach: asks, and carries the answer out unless the
    /// person's came first.
    private func consult(from before: SessionRun, to now: SessionRun) {
        guard before.breach == nil, let held = now.breach, held.askUntil != nil, held.restUntil == nil, now.coachReachable,
            let coach, let ref = now.ref
        else { return }
        let ask = BreachAsk(
            kind: held.breach.kind, step: held.breach.step, value: held.breach.value, bpm: now.heart.now, ref: "\(ref)",
            spec: snapshotOf(now.plan)?.spec)
        Task {
            let answer = await coach.answer(ask)
            guard let current = run, current.id == now.id, current.breach?.breach == held.breach, current.breach?.restUntil == nil else { return }
            guard let answer else {
                apply(.coach(reachable: false))
                return apply(.coach(reachable: true))
            }
            if let plan = answer.plan { apply(.revise(plan)) }
            apply(.decide(answer.decision.verdict, restSeconds: answer.decision.restSec))
            coachSays = answer.decision.why
            runtime.speak(answer.decision.why)
        }
    }

    /// Moves the run's clocks on, and says when they next change something. Redraws nothing while no step has ended.
    private func beat() -> Date? {
        guard var current = run, let journal else { return nil }
        let before = current
        let now = max(journal.clock(), lastAt)
        current.pass(at: now)
        if current != before {
            lastAt = now
            run = current
            runtime.changed(from: before, to: current, by: nil, at: now, journal: journal)
            follow(from: before, to: current)
            consult(from: before, to: current)
        } else {
            runtime.moved(current, at: now)
            sendCue()
        }
        runtime.sound(current, at: now)
        return current.nextChange(after: now)
    }

    /// True when the run's log was saved.
    @discardableResult func end(save: Bool) async -> Bool {
        guard let current = run, let journal else { return false }
        let saved = await runtime.ended(current, save: save && !refusesSaves, journal: journal)
        var word = LiveMessage(.end)
        word.id = current.id
        word.save = saved
        // The log is safe: Health takes seconds to close a workout, and nobody waits for it.
        closing = Task { [watch, workouts, word] in
            _ = await watch.send(word)
            await workouts.end(save: saved)
        }
        run = nil
        recorder = .none
        recording?.cancel()
        recording = nil
        lastAt = .distantPast
        return saved
    }

    /// For renders and a resumed run.
    func hold(_ run: SessionRun?, recorder: SessionRecorder = .none) {
        self.run = run
        self.recorder = recorder
    }

    /// A button on the Lock Screen player.
    func control(_ control: SessionControl) async {
        switch control {
        case .done: await command(.done, at: journal?.clock() ?? Date())
        case .next: apply(.next)
        case .pause: apply(.pause)
        case .resume: apply(.resume)
        }
    }

    /// The player has gone on from a session the wrist ended.
    func seenWristEnd() { endedOnWrist = nil }

    // MARK: Inside

    private func begin(_ plan: SessionPlan, ref: SessionRef?, at: Date) throws(SessionStartRefusal) {
        guard run == nil, let journal else { throw .running }
        let person = journal.sessionPerson
        let started = SessionRun(
            id: UUID().uuidString, ref: ref, plan: plan, startedAt: at, hrMax: person.hrMax, pregnant: person.pregnant,
            hrMeds: person.hrMeds, lastDone: journal.sessionLogs.lastDone, inPounds: person.inPounds)
        run = started
        lastAt = at
        endedOnWrist = nil
        coachSays = nil
        runtime.started(started, journal: journal)
        runtime.tick { [weak self] in self?.beat() }
        findCoach()
    }

    /// The Watch and the phone's own workout pause and go on with the run, and the Watch shows each new step.
    private func follow(from before: SessionRun, to now: SessionRun) {
        if before.paused != now.paused {
            var word = LiveMessage(.command)
            word.c = (now.paused ? LiveMessage.Command.pause : .resume).rawValue
            Task { [recorder] in
                switch recorder {
                case .watch: _ = await watch.send(word)
                case .phone: now.paused ? await workouts.pause() : await workouts.resume()
                case .asking, .none: break
                }
            }
        }
        sendCue()
    }

    private func sendCue() {
        guard recorder == .watch, let cue = runtime.newCue(run, at: journal?.clock() ?? Date()) else { return }
        Task { _ = await watch.send(.cue(cue)) }
    }

    /// This phone records: a strap or earbuds give the heart rate, and Health gets the workout.
    private func record(_ run: SessionRun) {
        recording?.cancel()
        recording = Task { [weak self] in
            guard let self, let journal else { return }
            await closing?.value
            // The session's clock waits while iOS asks about Health over it.
            let asks = await workouts.willAsk()
            if asks, self.run?.id == run.id { apply(.pause) }
            let allowed = await workouts.connect()
            guard self.run?.id == run.id else { return }
            if asks { apply(.resume) }
            guard allowed else {
                recorder = .none
                return
            }
            recorder = .phone
            let events = await workouts.start(
                id: run.id, kind: run.plan.kind.rawValue, activity: journal.sessionPerson.cardio, at: run.startedAt)
            for await event in events {
                guard self.run?.id == run.id else { return }
                switch event {
                case .heart(let bpm): apply(.heart(bpm: bpm))
                case .paused: if self.run?.paused == false { apply(.pause) }
                case .resumed: if self.run?.paused == true { apply(.resume) }
                case .ended: if recorder == .phone { recorder = .none }
                }
            }
        }
    }

    // MARK: From the wrist

    private func hear(_ message: LiveMessage) async {
        guard let journal else {
            if message.by == "watch" { waiting = message }
            return
        }
        // Sent when it happened: a word the link held back still lands at its own time.
        let now = journal.clock()
        let at = message.at.map { min(Date(timeIntervalSince1970: $0), now) } ?? now
        guard let run else {
            if message.by == "watch", ["starting", "running", "paused"].contains(message.st ?? "") { await startedOnWrist(message) }
            return
        }
        // Late word of an earlier workout says nothing about this one.
        guard at >= run.startedAt.addingTimeInterval(-5) else { return }
        switch message.kindRead {
        case .vitals:
            recorder = .watch
            if let bpm = message.bpm { apply(.heart(bpm: Int(bpm)), at: at) }
        case .stop:
            if let bpm = message.bpm { apply(.watchStop(bpm: Int(bpm)), at: at) }
        case .command:
            await command(message.command, at: at)
        case .state:
            await state(message, run: run)
        case .mark:
            runtime.say(message.s, message.w, run: run, at: now)
        case .failed:
            if recorder == .asking { record(run) }
        case .ended:
            apply(.heartEnded(avg: message.avg.map(Int.init), peak: message.peak.map(Int.init)), at: at)
            // The wrist's End, heard by the road that always arrives, or a workout the Watch ended.
            if message.by == "watch" || recorder == .watch { await endFromWrist(at: at, save: message.save) }
        default: break
        }
    }

    private func command(_ command: LiveMessage.Command?, at: Date) async {
        guard let run else { return }
        switch command {
        case .done:
            if run.phase == .waiting, let set = run.draft(run.step) { apply(.setDone(set), at: at) } else { apply(.next, at: at) }
        case .next: apply(.next, at: at)
        case .pause: if !run.paused { apply(.pause, at: at) }
        case .resume: run.breach == nil ? apply(.resume, at: at) : apply(.answer(.carryOn), at: at)
        case .end: await endFromWrist(at: at, save: nil)
        case nil: break
        }
    }

    private func state(_ message: LiveMessage, run: SessionRun) async {
        switch message.st {
        case "running":
            if recorder != .watch {
                recorder = .watch
                runtime.forgetCue()
            }
            if run.paused, run.breach == nil { apply(.resume) } else { sendCue() }
        case "paused":
            recorder = .watch
            if !run.paused { apply(.pause) }
        // The Watch's workout is over and it said nothing more: the session goes on without it.
        case "ended" where recorder == .watch: recorder = .none
        case "idle" where recorder == .asking: record(run)
        default: break
        }
    }

    /// The run keeps the wrist's own end time, and the log saves what is worth saving.
    private func endFromWrist(at: Date, save: Bool?) async {
        guard let id = run?.id else { return }
        apply(.end, at: at)
        guard let run, run.id == id else { return }
        let saved = await end(save: save != false && run.worthSaving(at: at))
        if saved { endedOnWrist = id }
    }

    /// A session started on the wrist: today's, by the id the phone published it under.
    private func startedOnWrist(_ message: LiveMessage) async {
        guard let journal, let id = message.id else { return }
        guard let planned = journal.scheduled(count: 3).first(where: { $0.wireID == id }) else {
            waiting = journal.heardFromServer([.trainingProfiles]) ? nil : message
            return
        }
        waiting = nil
        let at = message.t0.map(Date.init(timeIntervalSince1970:)) ?? journal.clock()
        guard (try? begin(planned.plan, ref: SessionRef.parse(planned.ref.map(JSONValue.string)), at: at)) != nil, let run else { return }
        recorder = .watch
        // The wrist knows the title; it needs the ceiling, the zones and the first step.
        _ = await watch.send(runtime.beginning(run, journal, as: id))
        sendCue()
    }

    /// Today's sessions on the wrist, sent again whenever the plan, the day or what was logged changes them.
    private func keepPublished(_ journal: JournalModel) {
        publishing?.cancel()
        publishing = Task { [weak self, weak journal] in
            await journal?.recordsLoaded()
            var last: TrainToday?
            for await today in Observations({ [weak journal] in journal?.trainToday }) {
                guard let self, let today, !Task.isCancelled else { return }
                if today != last {
                    last = today
                    await watch.push(today)
                }
                if let held = waiting { await startedOnWrist(held) }
            }
        }
    }
}

/// The coach as a session under way reaches it.
@MainActor protocol SessionCoaching: AnyObject {
    /// Whether it can be asked, now and as that changes.
    func reachable() -> AsyncStream<Bool>
    /// Its answer to a broken bound, with the session's plan when it changed what is ahead; nil when it gave none in time.
    func answer(_ ask: BreachAsk) async -> (decision: BreachDecision, plan: SessionPlan?)?
}

/// What a session needs to know of the person.
struct SessionPerson: Equatable, Sendable {
    var hrMax: Int?
    var pregnant = false
    /// A medicine holds the heart rate down, so no range or ceiling is judged.
    var hrMeds = false
    var cardio = "walking"
    var inPounds = false
}

extension ScheduledSession {
    /// The id a session carries to the Watch and back.
    var wireID: String { ref ?? plan.key }
}

extension JournalModel {
    var sessionPerson: SessionPerson {
        guard let profile = trainingProfile else { return SessionPerson() }
        let answers = appState.intake.answers
        let given = { (id: String) in answers.first { $0.id == id && !$0.answer.skipped }?.answer }
        return SessionPerson(
            hrMax: HeartRate.max(birthYear: Int(profile.birthYear), year: today.year),
            pregnant: given("body.pregnancy")?.choices?.first?.hasPrefix("Pregnant:") ?? false,
            hrMeds: given("health.hrMeds")?.yes ?? false, cardio: profile.cardio.rawValue, inPounds: profile.liftsInPounds)
    }

    /// Today's sessions as the wrist lists them.
    var trainToday: TrainToday {
        let person = sessionPerson
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return TrainToday.build(
            scheduled(count: TrainToday.maxSessions).map { s in
                TrainToday.Planned(
                    id: s.wireID, title: s.plan.title, kind: s.plan.kind.rawValue, minutes: Int32(s.plan.minutes), at: s.at,
                    stop: person.hrMax.flatMap {
                        Bounds.stopBpm(s.plan, hrMax: $0, pregnant: person.pregnant, hrMeds: person.hrMeds)
                    }.map { Int32($0) })
            }, now: clock(), cardio: person.cardio, hrMax: person.hrMax.map { Int32($0) }, calendar: calendar)
    }
}
