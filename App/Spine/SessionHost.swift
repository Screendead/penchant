import Actions
import CoachPhone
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

/// What records the workout and reads the heart: exactly one of the two while a session runs, wherever Health allows it.
enum SessionRecorder: String, Equatable, Sendable {
    /// The Watch was asked and has not said yet that its workout runs.
    case asking
    case watch, phone
    /// Health is not allowed here and no Watch records. The session still runs and is logged.
    case none
}

/// A session opened and not yet begun: its page is up, and nothing runs until its own Start.
struct ReadySession: Equatable {
    var plan: SessionPlan
    var ref: SessionRef?
    /// The owed session this one stands in for, a `SessionRef`'s text.
    var makesUp: String?
}

/// How the last session closed, for the player to go on from.
enum SessionClose: Equatable, Sendable {
    /// Its log has its id.
    case saved(SessionRun)
    /// Discarded, or under a minute with nothing done.
    case dropped
}

/// The running session, one per app process. Screens only observe it: dismissing, replacing or popping the player
/// does nothing to the run.
///
/// The Watch only records: this decides whose workout it is, when it is over and what is logged. Every word from the
/// wrist names its workout, which is the id of the log it leaves, so a log is written once however often its end is
/// heard; a workout this phone has closed, or knows nothing of, is told to end whenever it speaks.
@MainActor @Observable final class SessionHost {
    private(set) var run: SessionRun? {
        didSet { if (run == nil) != (oldValue == nil) { journal?.inSession = run != nil } }
    }
    private(set) var recorder: SessionRecorder = .none { didSet { if run != nil { runtime.recorded(by: recorder, journal) } } }
    /// Nil until a session closes, and again once the player has gone on or another begins.
    private(set) var closed: SessionClose?
    /// The session is over and its log would not save: the person saves it again or discards it.
    private(set) var unsaved = false
    /// A session begun on the wrist, which the player opens for; `shownWrist` once it has.
    private(set) var fromWrist = false
    func shownWrist() { fromWrist = false }
    /// Why the Watch gives no heart rate, for the player to say while none is read.
    private var link: String?
    /// The run's place in the last reading's range, and the step whose range was reached: felt once a step, and only from
    /// outside it.
    @ObservationIgnored private var outside: Int?
    @ObservationIgnored private var inRange: Int?
    /// The session whose page the player shows while none runs.
    private(set) var ready: ReadySession?
    /// Who is asked when a bound breaks; nil with no conversation open.
    @ObservationIgnored weak var coach: (any SessionCoaching)?
    /// Set while delete account runs: a session ended from the Watch or the Live Activity must not write a log
    /// after its collection was swept.
    @ObservationIgnored var refusesSaves = false
    /// How long a Watch app that opened has to say its workout runs.
    @ObservationIgnored var watchPatience: Duration = .seconds(30)
    @ObservationIgnored private weak var journal: JournalModel?
    @ObservationIgnored private var workouts: any WorkoutRunning = PreviewWorkouts()
    @ObservationIgnored private var watch: any WatchWorkoutLinking = PreviewWatchWorkouts()
    @ObservationIgnored private var watchStatus: @Sendable () async -> WatchStatus = { .none }
    @ObservationIgnored private let runtime = SessionRuntime()
    @ObservationIgnored private let defaults: UserDefaults
    /// The account the run belongs to.
    @ObservationIgnored private var owner: String?
    /// One listener for the life of the process: the link's stream ends with the task that reads it.
    @ObservationIgnored private var listening: Task<Void, Never>?
    @ObservationIgnored private var publishing: Task<Void, Never>?
    @ObservationIgnored private var asking: Task<Void, Never>?
    @ObservationIgnored private var planned: Task<Void, Never>?
    @ObservationIgnored private var recording: Task<Void, Never>?
    /// The log being written and the session closing after it; nothing changes the run meanwhile.
    @ObservationIgnored private var saving: Task<Void, Never>?
    /// The last session's workout closing, which the next one's waits for.
    @ObservationIgnored private(set) var closing: Task<Void, Never>?
    /// The journal's plan and logs have loaded, so a word about a workout can be placed.
    @ObservationIgnored private var placeable = false
    /// Words that could not be placed yet: heard before the journal opened, or naming a session it does not know yet.
    @ObservationIgnored private var held: [LiveMessage] = []
    /// The workout on the Watch that records this session, until it has taken the run's own id.
    @ObservationIgnored private var wrist: String?
    /// The Watch was asked for this session or has spoken of it, so it hears how it ends.
    @ObservationIgnored private var onWatch = false
    /// The Watch made the pause, so its going on ends it. A pause made here stays.
    @ObservationIgnored private var pausedByWatch = false
    @ObservationIgnored private var lastAt = Date.distantPast

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    /// Called each time a journal opens; a run found in the sealed device file `session-run` with no end resumes.
    func attach(
        _ journal: JournalModel, workouts: any WorkoutRunning, watch: any WatchWorkoutLinking, notifier: any Notifying,
        watchStatus: @escaping @Sendable () async -> WatchStatus = { .none }
    ) {
        self.journal = journal
        journal.inSession = run != nil
        refusesSaves = false
        placeable = false
        self.workouts = workouts
        self.watch = watch
        self.watchStatus = watchStatus
        runtime.notifier = notifier
        if run != nil, owner != journal.uid { leave() }
        if run == nil, let resumed = runtime.resume(journal) {
            resume(resumed.run, recordedBy: resumed.by, journal)
        } else if run == nil {
            // The app died after a session closed and before its workout did.
            Task {
                if let id = await workouts.recovered(), run?.id != id { await workouts.end(save: past(id)?.log != nil) }
            }
        }
        if listening == nil {
            listening = Task { [weak self] in
                for await message in watch.messages() { await self?.hear(message) }
            }
        }
        keepPublished(journal)
        journal.live = { [weak self] in self?.live }
        followPlan(journal)
    }

    private func resume(_ resumed: SessionRun, recordedBy by: SessionRecorder, _ journal: JournalModel) {
        run = resumed
        owner = journal.uid
        runtime.tick { [weak self] in self?.beat() }
        findCoach()
        if resumed.finished {
            onWatch = by == .watch
            recorder = by
            Task {
                _ = await workouts.recovered()
                if run?.id == resumed.id { finished() }
            }
            return
        }
        switch by {
        case .watch:
            onWatch = true
            recorder = .watch
        case .asking: ask(resumed)
        case .phone, .none:
            Task {
                _ = await workouts.recovered()
                if run?.id == resumed.id, recorder == .none { record(resumed, from: journal.clock()) }
            }
        }
    }

    /// Opens `plan`'s page in the player; nothing while a session runs, which the player then shows.
    func prepare(_ plan: SessionPlan, ref: SessionRef?, makesUp: String? = nil) {
        guard run == nil else { return }
        closed = nil
        ready = ReadySession(plan: plan, ref: ref, makesUp: makesUp)
    }

    func prepare(_ s: ScheduledSession) { prepare(s.plan, ref: SessionRef.parse(s.ref.map(JSONValue.string))) }

    func start(_ session: ReadySession, from source: SessionStartSource) throws(SessionStartRefusal) {
        guard let journal else { throw .running }
        try begin(session.plan, ref: session.ref, at: journal.clock(), makesUp: session.makesUp)
        if let run { ask(run) }
    }

    func start(_ plan: SessionPlan, ref: SessionRef?, from source: SessionStartSource) throws(SessionStartRefusal) {
        try start(ReadySession(plan: plan, ref: ref), from: source)
    }

    /// The page was left without starting.
    func unready() { ready = nil }

    /// The Watch first, and this phone when it does not take the workout.
    private func ask(_ run: SessionRun) {
        recorder = .asking
        asking = Task {
            await askFirst(run)
            guard let journal, stillAsking(run) else { return }
            let status = await watchStatus()
            guard status.present else {
                guard stillAsking(run) else { return }
                link = status.paired ? "Penchant isn’t on your Watch, so heart rate isn’t live" : "No Apple Watch paired, so heart rate isn’t live"
                return record(run, from: run.startedAt)
            }
            onWatch = true
            Diag.event(.watchStartAsked)
            let opened = await watch.open(runtime.beginning(run, journal))
            if opened, stillAsking(run) { try? await Task.sleep(for: watchPatience) }
            guard stillAsking(run) else { return }
            Diag.event(opened ? .watchStartTimeout : .watchStartRefused)
            recordInstead(run, why: opened ? "Your Watch didn’t answer. Unlock it, open Penchant on it, and try again."
                : "Penchant didn’t open on your Watch. Unlock it, keep it near, and try again.")
        }
    }

    /// Why no rate shows, in one line; nil where only the readings can say.
    var quiet: String? { recorder == .asking ? "Starting on your Watch…" : recorder == .watch ? nil : link }

    private func stillAsking(_ run: SessionRun) -> Bool { !Task.isCancelled && self.run?.id == run.id && recorder == .asking }

    /// iOS's own questions, about Health and about the alerts a locked phone needs at each step, with the session's
    /// clock held while they are over the player.
    private func askFirst(_ run: SessionRun) async {
        let (health, alerts) = await unasked()
        guard health || alerts, self.run?.id == run.id else { return }
        let holds = self.run?.paused == false
        if holds { apply(.pause) }
        if health { _ = await workouts.connect() }
        if alerts { _ = await runtime.notifier.ask() }
        if holds, self.run?.id == run.id, self.run?.paused == true { apply(.resume) }
    }

    /// Whether iOS has yet to ask about Health, and about alerts. A system service that never answers must not keep the
    /// workout from being recorded, so each has `answerWait`.
    private func unasked() async -> (health: Bool, alerts: Bool) {
        let found = Unasked(), gate = WaitGate()
        let asked = Task {
            found.health = await workouts.willAsk()
            found.alerts = await runtime.notifier.permission() == .notAsked
            gate.open()
        }
        let late = Task {
            try? await Task.sleep(for: answerWait)
            gate.open()
        }
        await gate.wait()
        asked.cancel()
        late.cancel()
        return (found.health, found.alerts)
    }

    private final class Unasked {
        var health = false
        var alerts = false
    }

    @ObservationIgnored var answerWait = Duration.seconds(3)

    /// Who made a change: the workout's own words are not sent back to it.
    private enum Source { case phone, wrist, workout }

    func apply(_ op: SessionOp) { apply(op, at: journal?.clock() ?? Date()) }

    private func apply(_ op: SessionOp, at: Date, by source: Source = .phone) {
        guard saving == nil, var current = run, let journal else { return }
        let before = current
        let now = max(at, lastAt)
        lastAt = now
        current.apply(op, at: now)
        moved(from: before, to: current, by: op, at: now, source: source, journal)
    }

    private func moved(
        from before: SessionRun, to current: SessionRun, by op: SessionOp?, at now: Date, source: Source = .phone, _ journal: JournalModel
    ) {
        run = current
        if before.paused != current.paused { pausedByWatch = current.paused && source != .phone }
        runtime.changed(from: before, to: current, by: op, at: now, journal: journal)
        follow(from: before, to: current, source)
        consult(from: before, to: current)
        markReached(current, at: now)
        if current.finished, !before.finished, op != .end { finished() }
    }

    private func markReached(_ run: SessionRun, at now: Date) {
        let pulse = Pulse(run: run, now: now, link: nil)
        guard run.phase == .running, run.breach == nil, let side = pulse.side else { return }
        if side != 0 {
            outside = run.step
        } else if outside == run.step, inRange != run.step {
            inRange = run.step
            runtime.reached()
        }
    }

    // MARK: The coach

    /// The session under way, or the one about to start, as a coach's turn carries it.
    private var live: WireValue? {
        if let run, !run.finished, let ref = run.ref {
            let now = run.steps.dropFirst(run.step).first { $0.kind != .rest }
            let set = run.draft(run.step), after = run.steps.dropFirst(run.step + 1).first { $0.kind != .rest }
            return TrainingParts.live(
                ref: ref.description, step: run.current?.specStep ?? 0, spec: snapshotOf(run.plan)?.spec,
                on: BreachAsk.words(now, kg: set?.kg), next: BreachAsk.words(after))
        }
        guard let ready, let ref = ready.ref else { return nil }
        return TrainingParts.live(ref: ref.description, step: 0, spec: snapshotOf(ready.plan)?.spec)
    }

    /// A change to the plan while its session runs, by the coach or by hand, lands in the steps still ahead.
    private func followPlan(_ journal: JournalModel) {
        planned?.cancel()
        planned = Task { [weak self, weak journal] in
            var last: SessionSnapshot?
            var ref: String?
            for await seen in Observations({ [weak self, weak journal] () -> (ref: String?, saved: SessionSnapshot?) in
                let ref = (self?.run?.ref ?? self?.ready?.ref)?.description
                return (ref, journal?.coachState.weeks.lazy.flatMap(\.sessions).first { $0.ref.description == ref }?.snapshot)
            }) {
                guard let self, let journal, !Task.isCancelled else { return }
                defer { (ref, last) = (seen.ref, seen.saved) }
                // Another session, or the plan as it stood when this one opened.
                guard let key = seen.ref, key == ref, let saved = seen.saved, saved != last,
                    let plan = journal.scheduled(count: 14).first(where: { $0.ref == key })?.plan
                else { continue }
                if let run, !run.finished { if run.plan != plan { apply(.revise(plan)) } } else if ready != nil { ready?.plan = plan }
            }
        }
    }

    /// Whether a coach can be asked, learnt before a bound breaks: a breach holds the session only for one that can.
    private func findCoach() {
        guard let id = run?.id, let coach else { return }
        Task {
            for await open in coach.reachable() {
                guard run?.id == id else { return }
                if run?.coach != open { apply(.coach(open)) }
            }
        }
    }

    /// The coach is being asked from now: asks it, and gives the run its answer unless that wait is over.
    private func consult(from before: SessionRun, to now: SessionRun) {
        guard let held = now.breach, held.asking, before.breach?.asking != true else { return }
        guard let coach, let ref = now.ref else { return apply(.noAnswer) }
        let ask = BreachAsk(
            kind: held.breach.kind, step: held.breach.step, value: held.breach.value, bpm: now.heart.now, ref: "\(ref)",
            spec: snapshotOf(now.plan)?.spec, on: BreachAsk.words(before.current, kg: now.sets.last { $0.step == before.current?.stepIndex }?.kg),
            next: BreachAsk.words(before.steps.dropFirst(before.step + 1).first { $0.kind != .rest }))
        Task {
            let answer = await coach.answer(ask)
            guard let current = run, current.id == now.id, current.breach?.asking == true, current.breach?.breach == held.breach else { return }
            guard let answer else { return apply(.noAnswer) }
            if let plan = answer.plan { apply(.revise(plan)) }
            let why = answer.decision.why
            apply(.decide(answer.decision.verdict, why: why, restSeconds: answer.decision.restSec, edited: answer.plan != nil))
            runtime.speak(why)
        }
    }

    /// Moves the run's clocks on, and says when they next change something. Redraws nothing while no step has ended.
    private func beat() -> Date? {
        guard saving == nil, let journal, let now = pass(to: journal.clock()), let run else { return nil }
        runtime.sound(run, at: now)
        return [run.nextChange(after: now), run.nextTick(after: now)].compactMap(\.self).min()
    }

    /// The time the run has reached; nil with no run.
    @discardableResult private func pass(to at: Date) -> Date? {
        guard saving == nil, var current = run, let journal else { return nil }
        let before = current
        let now = max(at, lastAt)
        current.pass(at: now)
        if current != before {
            lastAt = now
            moved(from: before, to: current, by: nil, at: now, journal)
        } else {
            runtime.moved(current, at: now)
            sendCue()
        }
        return now
    }

    // MARK: Closing

    /// Ends the session, saving its log or discarding it; a second call while the first runs does nothing. When the
    /// log will not save, the session is still there to save again.
    func end(save: Bool) async {
        guard run != nil, saving == nil else { return }
        // Over from the tap, not from when its log is in.
        if save, run?.finished == false { apply(.end) }
        await conclude(save: save).value
    }

    /// The last step is over, whoever ended it: nothing is left to ask.
    private func finished() {
        guard saving == nil else { return }
        _ = conclude(save: true)
    }

    private func conclude(save: Bool) -> Task<Void, Never> {
        let task = Task {
            await close(save: save)
            saving = nil
        }
        saving = task
        return task
    }

    private func close(save: Bool) async {
        guard let current = run, let journal else { return }
        let keeps = save && !refusesSaves && current.worthSaving(at: journal.clock())
        // The log first: until it is in, the session's file is its only copy and the Watch still records.
        if keeps, await !runtime.save(current, journal) {
            unsaved = true
            return
        }
        let log = keeps ? current.id : nil
        for name in Set([current.id, wrist ?? current.id]) { remember(name, log: log) }
        let word = onWatch ? endWord(id: current.wireID, run: wrist ?? current.id, save: keeps) : nil
        asking?.cancel()
        recording?.cancel()
        // Health takes seconds to close a workout, and nobody waits for it.
        closing = Task { [watch, workouts, closing, saves = keeps && recorder == .phone] in
            if let word { await watch.send(word) }
            await closing?.value
            await workouts.end(save: saves)
        }
        // Its alerts and its Lock Screen player go in their own time: a slow system service must not hold the person here.
        _ = runtime.closed(journal)
        clear()
        closed = log == nil ? .dropped : .saved(current)
    }

    /// Another account has opened: the last one's session goes with it, its workout kept in Health.
    private func leave() {
        let word = onWatch ? run.map { endWord(id: $0.wireID, run: wrist ?? $0.id, save: true) } : nil
        asking?.cancel()
        recording?.cancel()
        closing = Task { [watch, workouts, closing] in
            if let word { await watch.send(word) }
            await closing?.value
            await workouts.end(save: true)
        }
        // Its file went with the account's others at sign-out.
        _ = runtime.closed(nil)
        clear()
    }

    private func clear() {
        run = nil
        recorder = .none
        owner = nil
        unsaved = false
        link = nil
        wrist = nil
        onWatch = false
        pausedByWatch = false
        lastAt = .distantPast
    }

    private func endWord(id: String?, run: String?, save: Bool) -> LiveMessage {
        var word = LiveMessage(.end)
        word.id = id
        word.run = run
        word.save = save
        return word
    }

    /// For renders and a resumed run.
    func hold(_ run: SessionRun?, recorder: SessionRecorder = .none) {
        self.run = run
        self.recorder = recorder
        unsaved = run?.finished == true
    }

    /// Past every move left in the step under way, as a warm-up has several.
    func skipStep() {
        guard let from = run?.step, let moves = run?.current?.block.moves.count else { return }
        for _ in 0..<max(moves, 1) where run?.step == from && run?.finished == false { apply(.next) }
    }

    /// A button on the Lock Screen player.
    func control(_ control: SessionControl) async {
        switch control {
        case .done: await command(.done, shown: nil, at: journal?.clock() ?? Date())
        case .next: apply(.next)
        case .pause: apply(.pause)
        case .resume: apply(.resume)
        }
    }

    /// The player has gone on from the session that closed.
    func seenClose() { closed = nil }

    // MARK: Inside

    private func begin(_ plan: SessionPlan, ref: SessionRef?, at: Date, id: String = UUID().uuidString, makesUp: String? = nil) throws(SessionStartRefusal) {
        guard run == nil, let journal else { throw .running }
        var started = journal.sessionRun(id: id, ref: ref, plan: plan, startedAt: at)
        started.makesUp = makesUp
        owner = journal.uid
        run = started
        lastAt = at
        closed = nil
        link = nil
        ready = nil
        fromWrist = false
        runtime.started(started, journal: journal)
        runtime.tick { [weak self] in self?.beat() }
        findCoach()
    }

    /// The Watch and the phone's own workout pause and go on with the run, and the Watch shows each new step.
    private func follow(from before: SessionRun, to now: SessionRun, _ source: Source) {
        if before.paused != now.paused, source != .workout { hold(now.paused) }
        if recorder == .watch, before.breach?.breach.kind == .hrStop, now.breach == nil, !now.finished {
            clearStop()
        }
        sendCue()
    }

    private func hold(_ paused: Bool) {
        var word = LiveMessage(.command)
        word.c = (paused ? LiveMessage.Command.pause : .resume).rawValue
        word.run = wrist ?? run?.id
        Task { [recorder] in
            switch recorder {
            case .watch: await watch.send(word)
            case .phone: paused ? await workouts.pause() : await workouts.resume()
            case .asking, .none: break
            }
        }
    }

    private func clearStop() {
        var word = LiveMessage(.clear)
        word.run = wrist ?? run?.id
        Task { await watch.send(word) }
    }

    private func sendCue() {
        guard recorder == .watch, let cue = runtime.newCue(run, at: journal?.clock() ?? Date()) else { return }
        Task { await watch.send(.cue(cue)) }
    }

    private func recordInstead(_ run: SessionRun, why: String) {
        link = why
        record(run, from: run.startedAt)
    }

    /// This phone records: a strap or earbuds give the heart rate, and Health gets the workout.
    private func record(_ run: SessionRun, from start: Date) {
        recorder = .phone
        recording?.cancel()
        recording = Task { [weak self, closing] in
            await closing?.value
            guard let self, let journal, !Task.isCancelled else { return }
            let events = await workouts.start(
                id: run.id, kind: run.plan.kind.rawValue, activity: journal.sessionPerson.cardio, at: start)
            // The Watch took over, or the session ended, while Health was starting it.
            guard !Task.isCancelled else { return await workouts.end(save: false) }
            if self.run?.paused == true { await workouts.pause() }
            for await event in events {
                guard self.run?.id == run.id, recorder == .phone else { return }
                switch event {
                case .heart(let bpm): apply(.heart(bpm: bpm))
                case .paused: if self.run?.paused == false { apply(.pause, at: journal.clock(), by: .workout) }
                case .resumed: if self.run?.paused == true { apply(.resume, at: journal.clock(), by: .workout) }
                case .ended: recorder = .none
                }
            }
        }
    }

    /// The Watch's workout runs: it alone records from here, and it is told the step and any pause made without it.
    private func watchRecords() {
        guard recorder != .watch else { return }
        Diag.event(.watchStarted, ["from": .reason(recorder.rawValue)])
        asking?.cancel()
        recording?.cancel()
        recording = nil
        link = nil
        onWatch = true
        recorder = .watch
        runtime.forgetCue()
        closing = Task { [workouts, closing] in
            await closing?.value
            await workouts.end(save: false)
        }
    }

    // MARK: From the wrist

    private func hear(_ message: LiveMessage) async {
        await saving?.value
        guard !refusesSaves else { return }
        guard let journal, placeable || (run != nil && message.kindRead != .ended) else { return keep(message) }
        // Another account's, which the Watch says again once that account is open.
        guard message.uid == nil || message.uid == journal.uid else { return }
        // Sent when it happened: a word the link held back still lands at its own time.
        let now = journal.clock()
        let at = message.at.map { min(Date(timeIntervalSince1970: $0), now) } ?? now
        let name = message.workout
        if message.kindRead == .ended { return await ended(message, name, at: at, journal) }
        if let name, let past = past(name) { return over(message, saved: past.log != nil) }
        guard let run else { return await unplaced(message, name, journal) }
        // Late word of an earlier workout says nothing about this one.
        guard at >= run.startedAt.addingTimeInterval(-5) else { return }
        if message.kindRead == .failed { return recorder == .asking ? failed(run, why: message.why) : () }
        if message.st == "running" || message.st == "paused" { take(message, name, for: run, journal) }
        switch message.kindRead {
        case .vitals:
            if let bpm = message.bpm { apply(.heart(bpm: Int(bpm)), at: at) }
        case .stop:
            if let bpm = message.bpm { apply(.watchStop(bpm: Int(bpm)), at: at) }
            // Answered at once, or already: only a stop that waits for an answer keeps its screen.
            if self.run?.breach == nil { clearStop() }
        case .command:
            await command(message.command, shown: message.s.flatMap(ShownStep.init), at: at)
        case .state:
            await state(message, at: at)
        case .mark:
            runtime.say(message.s, message.w, run: run, at: now)
        default: break
        }
    }

    private func keep(_ message: LiveMessage) {
        let live: Set<LiveMessage.Kind?> = [.vitals, .state]
        if live.contains(message.kindRead) { held.removeAll { live.contains($0.kindRead) } }
        held = (held + [message]).suffix(32)
    }

    private func failed(_ run: SessionRun, why: String?) {
        Diag.event(.watchFailed, ["reason": .reason(checking: why ?? "ended")])
        asking?.cancel()
        recordInstead(
            run,
            why: why == "health" ? "Allow Health on your Watch: open Penchant on it, then try again."
                : "Your Watch couldn’t begin the workout. Try again; if it keeps failing, restart your Watch and iPhone.")
    }

    /// The Watch has one workout, so while a session runs here a live one is this session's, whatever it was started
    /// as; it is told whose it is until it says so itself.
    private func take(_ message: LiveMessage, _ name: String?, for run: SessionRun, _ journal: JournalModel) {
        // A word sent before it took the run's id may still arrive after one with it.
        if wrist != run.id { wrist = name ?? wrist }
        watchRecords()
        guard message.kindRead == .state, message.run == nil ? message.id != run.wireID : message.run != run.id else { return }
        let begin = runtime.beginning(run, journal)
        Task { await watch.send(begin) }
    }

    private func command(_ command: LiveMessage.Command?, shown: ShownStep?, at: Date) async {
        // The clock may have moved the session on while the phone slept: the tap is about where it is now.
        pass(to: at)
        await saving?.value
        guard let run, !run.finished else { return }
        switch command {
        case .done where run.breach != nil: actFromWrist(at: at)
        case .done:
            guard reach(shown, at: at), let run = self.run else { return }
            if run.phase == .waiting, let set = run.draft(run.step) {
                apply(.setDone(set), at: at, by: .wrist)
            } else {
                apply(.next, at: at, by: .wrist)
            }
        case .next:
            guard reach(shown, at: at) else { return }
            apply(.next, at: at, by: .wrist)
        case .pause: if !run.paused { apply(.pause, at: at, by: .wrist) }
        case .resume: run.breach == nil ? apply(.resume, at: at, by: .wrist) : actFromWrist(at: at)
        case .end: await endFromWrist(at: at)
        case nil: break
        }
    }

    /// The wrist has no breach panel: its Done and its Carry on are the panel's one button, once there is a verdict to act on.
    private func actFromWrist(at: Date) {
        guard let stage = run?.breach?.stage, stage == .verdict || stage == .resting else { return }
        apply(.act, at: at, by: .wrist)
    }

    /// Brings the run to the step the wrist showed at the tap, whose clock may run a moment ahead of this one's. False
    /// when that step is already over: a second tap before the next step had reached the wrist.
    private func reach(_ shown: ShownStep?, at: Date) -> Bool {
        guard let shown, run?.breach == nil else { return true }
        for _ in 0..<4 {
            guard let run, run.step < shown.step, !run.finished else { break }
            apply(.next, at: at, by: .wrist)
        }
        guard let run else { return false }
        return run.step == shown.step && (run.move(at: max(at, lastAt))?.index ?? 0) <= shown.move
    }

    private func state(_ message: LiveMessage, at: Date) async {
        guard let run, message.workout.map({ $0 == run.id || $0 == wrist }) ?? true else { return }
        Diag.event(.watchState, ["state": .reason(checking: message.st ?? "none"), "named": .bool(message.run == run.id)])
        switch message.st {
        case "running":
            if run.paused, run.breach == nil {
                pausedByWatch ? apply(.resume, at: at, by: .workout) : hold(true)
            }
        case "paused": if !run.paused { apply(.pause, at: at, by: .workout) }
        // The link saw the workout end; the Watch's own word, with its figures, may still be on its way.
        case "ended" where recorder == .watch: return await endFromWrist(at: at)
        default: return
        }
        // Its link may be a new one, with nothing said over it yet.
        runtime.forgetCue()
        sendCue()
    }

    /// The run keeps the wrist's own end time.
    private func endFromWrist(at: Date) async {
        guard run != nil, saving == nil else { return }
        apply(.end, at: at, by: .wrist)
        await conclude(save: true).value
    }

    // MARK: Workouts with no session here

    /// A workout ended on the Watch. The answer is given once its log is safe: until then the Watch keeps the word and
    /// says it again.
    private func ended(_ message: LiveMessage, _ name: String?, at: Date, _ journal: JournalModel) async {
        let named = name.flatMap { past($0) }
        Diag.event(
            .watchEnd,
            [
                "by": .reason(checking: message.by ?? "none"), "running": .bool(run != nil), "closed": .bool(named != nil),
                "discarded": .bool(message.why == LiveMessage.discarded), "health": .bool(message.save == true),
                "heart": .bool(message.avg != nil),
            ])
        if named == nil, let run, name == run.id || name == wrist || message.by != "watch",
            at >= run.startedAt.addingTimeInterval(-5)
        {
            // Before it ever ran: it could not start.
            guard recorder == .watch else {
                if recorder == .asking { failed(run, why: nil) }
                return settled(message)
            }
            apply(.heartEnded(avg: message.avg.map(Int.init), peak: message.peak.map(Int.init)), at: at, by: .workout)
            await endFromWrist(at: at)
            // Not saved: said again, it tries again.
            guard self.run == nil else { return }
            if past(run.id)?.log != nil { await fill(run.id, message, journal) }
            return settled(message)
        }
        if message.why == LiveMessage.discarded || (named != nil && named?.log == nil) { return settled(message) }
        if let log = named?.log ?? journal.log(of: message, name) {
            return await fill(log, message, journal) ? settled(message) : ()
        }
        guard message.by == "watch", let name, let t0 = message.t0, message.run != nil || message.save != false else {
            return settled(message)
        }
        await log(message, name, from: Date(timeIntervalSince1970: t0), to: at, journal)
    }

    /// Writes the log of a session done on the wrist alone: when it was and what the heart did. Which sets were done
    /// nobody told the phone.
    private func log(_ message: LiveMessage, _ name: String, from start: Date, to end: Date, _ journal: JournalModel) async {
        let planned = message.id.flatMap { journal.planned($0, at: start) }
        if planned == nil, !journal.heardFromServer([.trainingProfiles, .coachState]) { return keep(message) }
        let active = min(message.secs ?? .infinity, end.timeIntervalSince(start))
        let plan = planned?.plan ?? .unplanned(message, seconds: active)
        var run = journal.sessionRun(id: name, ref: SessionRef.parse(message.id.map(JSONValue.string)), plan: plan, startedAt: start)
        run.apply(.pause, at: start.addingTimeInterval(active))
        run.apply(.heartEnded(avg: message.avg.map(Int.init), peak: message.peak.map(Int.init)), at: end)
        run.apply(.end, at: end)
        guard var log = run.log(outcome: run.outcome, at: end, zone: journal.timeZone) else { return settled(message) }
        log.results = []
        log.timeline = []
        log.heart?.minutes = min(max(Int(active / 60), 1), 600)
        // Known before it is written: the same end may be heard again meanwhile.
        remember(name, log: name)
        guard await runtime.write(log, journal) else { return forget(name) }
        settled(message)
    }

    /// Gives a saved log the Watch's own figures, which cover the readings the link dropped. True unless it could not
    /// be written.
    @discardableResult private func fill(_ log: String, _ message: LiveMessage, _ journal: JournalModel) async -> Bool {
        guard let avg = message.avg, let peak = message.peak else { return true }
        let heart = SessionFillHeart.Input(
            logID: log, minutes: Int64((message.secs ?? 60) / 60), avgBpm: Int64(avg), maxBpm: Int64(peak))
        // Quietly: nobody asked for it just now.
        return (try? await journal.runner.run(SessionFillHeart.self, heart, ctx: journal.context(via: .watch), confirmed: true)) != nil
    }

    private func settled(_ message: LiveMessage) {
        guard let name = message.run else { return }
        var word = LiveMessage(.logged)
        word.run = name
        Task { await watch.send(word) }
    }

    /// Tells a workout that goes on after its session has closed that it is over.
    private func over(_ message: LiveMessage, saved: Bool) {
        guard message.st == "running" || message.st == "paused" else { return }
        let word = endWord(id: message.id, run: message.workout, save: saved)
        Task { await watch.send(word) }
    }

    private func unplaced(_ message: LiveMessage, _ name: String?, _ journal: JournalModel) async {
        if journal.sessionLogs.contains(where: { $0.id == name }) {
            over(message, saved: true)
        } else if message.by == "watch" {
            if message.st == "running" || message.st == "paused" { startedOnWrist(message, name, journal) }
        } else {
            // Asked for here by a session that has since ended, and that never heard from it: this phone recorded that.
            over(message, saved: false)
        }
    }

    /// A session started on the wrist: today's, by the id the phone published it under.
    private func startedOnWrist(_ message: LiveMessage, _ name: String?, _ journal: JournalModel) {
        guard let id = message.id else { return }
        let at = message.t0.map(Date.init(timeIntervalSince1970:)) ?? journal.clock()
        guard let planned = journal.planned(id, at: at) else {
            if !journal.heardFromServer([.trainingProfiles]) { keep(message) }
            return
        }
        let ref = SessionRef.parse(planned.ref.map(JSONValue.string))
        guard (try? begin(planned.plan, ref: ref, at: at, id: name ?? UUID().uuidString)) != nil, let run else { return }
        fromWrist = true
        wrist = name
        watchRecords()
        // The wrist knows the title; it needs the ceiling, the zones and the first step.
        let begin = runtime.beginning(run, journal)
        Task { await watch.send(begin) }
        if message.st == "paused" { apply(.pause, at: journal.clock(), by: .workout) }
        sendCue()
    }

    // MARK: Sessions closed

    /// A workout whose session has closed, by its name and the log it left, if any.
    private struct Past: Codable {
        var name: String
        var log: String?
    }

    private var pastKey: String? { journal.map { "session.closed.\($0.uid)" } }
    private var pasts: [Past] {
        pastKey.flatMap(defaults.data(forKey:)).flatMap { try? JSONDecoder().decode([Past].self, from: $0) } ?? []
    }

    private func past(_ name: String) -> Past? { pasts.last { $0.name == name } }
    private func remember(_ name: String, log: String?) { keep(pasts.filter { $0.name != name } + [Past(name: name, log: log)]) }
    private func forget(_ name: String) { keep(pasts.filter { $0.name != name }) }

    /// More than a Watch out of reach comes back with.
    private func keep(_ pasts: [Past]) {
        if let pastKey { defaults.set(try? JSONEncoder().encode(Array(pasts.suffix(24))), forKey: pastKey) }
    }

    /// Today's sessions on the wrist, sent again whenever the plan, the day or what was logged changes them.
    private func keepPublished(_ journal: JournalModel) {
        publishing?.cancel()
        publishing = Task { [weak self, weak journal] in
            await journal?.recordsLoaded()
            guard let self, !Task.isCancelled else { return }
            placeable = true
            // The app died between a session's log and its file.
            if let run, saving == nil, journal?.sessionLogs.contains(where: { $0.id == run.id }) == true { finished() }
            var last: TrainToday?
            for await today in Observations({ [weak journal] in journal?.trainToday }) {
                guard let today, !Task.isCancelled else { return }
                if today != last {
                    last = today
                    await watch.push(today)
                }
                let words = held
                held = []
                for word in words { await hear(word) }
            }
        }
    }
}

/// The step a tap on the wrist was about: "12.2" is step 12, its third move.
private struct ShownStep {
    let step: Int
    let move: Int

    init?(_ s: String) {
        let parts = s.split(separator: ".").map { Int($0) }
        guard parts.count == 2, let step = parts[0], let move = parts[1] else { return nil }
        (self.step, self.move) = (step, move)
    }
}

extension LiveMessage {
    /// The workout this word is about, which is its log's id. A Watch app from before `run` gives the session and the
    /// start, which make the same name every time.
    fileprivate var workout: String? {
        if let run, run.wholeMatch(of: /[A-Za-z0-9_-]{1,128}/) != nil { return run }
        guard let id, let t0 else { return nil }
        return "w-\(id.prefix(64).replacing(/[^A-Za-z0-9_-]/, with: "-"))-\(Int64(t0))"
    }
}

/// The coach as a session under way reaches it.
@MainActor protocol SessionCoaching: AnyObject {
    /// What it can be asked, now and as that changes.
    func reachable() -> AsyncStream<CoachReach>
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
    /// The loads their kit makes.
    var loads: [LoadKind: [Double]] = [:]
}

extension SessionRun {
    /// The id the session carries to the Watch: the one today's list has it under.
    var wireID: String { ref?.description ?? plan.key }
}

extension SessionPlan {
    /// A session done on the wrist that the plan no longer has: one step, as long as it took.
    fileprivate static func unplanned(_ message: LiveMessage, seconds: TimeInterval) -> SessionPlan {
        let step = StepSpec(variant: "outside-other", seconds: min(max(Int(seconds), 10), 14_400))
        let kind = message.kind.flatMap(SessionKind.init) ?? .easy
        return planFromSnapshot(
            SessionSnapshot(
                key: "outside-other", spec: SessionSpec(kind: kind, title: message.title ?? "Workout", groups: [GroupSpec(steps: [step])]),
                minutes: min(max(Int(seconds / 60), 1), 600)))
    }
}

extension ScheduledSession {
    /// The id a session carries to the Watch and back.
    var wireID: String { ref ?? plan.key }
}

extension JournalModel {
    func sessionRun(id: String, ref: SessionRef?, plan: SessionPlan, startedAt: Date) -> SessionRun {
        let person = sessionPerson
        return SessionRun(
            id: id, ref: ref, plan: plan, startedAt: startedAt, hrMax: person.hrMax, pregnant: person.pregnant,
            hrMeds: person.hrMeds, lastDone: sessionLogs.lastDone, inPounds: person.inPounds, loads: person.loads)
    }

    /// The session the wrist had under `id` when it started: one still ahead, or that day's.
    fileprivate func planned(_ id: String, at start: Date) -> ScheduledSession? {
        if let ahead = scheduled(count: 3).first(where: { $0.wireID == id }) { return ahead }
        let state = coachState
        return trainingProfile.flatMap {
            upcoming(
                profile: $0, logs: sessionLogs, now: start, count: 1, days: days, authored: state.weeks, coachRuns: state.runsPlan
            ).first { $0.wireID == id }
        }
    }

    /// The log a workout left: under its own name, or by hand or from another start for the same session, unless that
    /// was over before this one began.
    fileprivate func log(of message: LiveMessage, _ name: String?) -> String? {
        if let name, sessionLogs.contains(where: { $0.id == name }) { return name }
        guard let id = message.id, let t0 = message.t0 else { return nil }
        let day = days.day(containing: Date(timeIntervalSince1970: t0)).text
        return sessionLogs.last {
            $0.outcome != .skipped && ($0.ref == id || ($0.ref == nil && $0.sessionKey == id && $0.plannedFor == day))
                && Double($0.loggedAtMs ?? .max) >= t0 * 1000
        }?.id
    }

    var sessionPerson: SessionPerson {
        guard let profile = trainingProfile else { return SessionPerson() }
        let answers = appState.intake.answers
        let given = { (id: String) in answers.first { $0.id == id && !$0.answer.skipped }?.answer }
        return SessionPerson(
            hrMax: HeartRate.max(birthYear: Int(profile.birthYear), year: today.year),
            pregnant: given("body.pregnancy")?.choices?.first?.hasPrefix("Pregnant:") ?? false,
            hrMeds: given("health.hrMeds")?.yes ?? false, cardio: profile.cardio.rawValue, inPounds: profile.liftsInPounds,
            loads: kitLoads(profile.kit))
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
