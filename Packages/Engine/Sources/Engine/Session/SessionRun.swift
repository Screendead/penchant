import Foundation
import Store
import Wire

/// A change to a running session, from the player, the Watch, the Live Activity, an intent or the coach.
public enum SessionOp: Equatable, Sendable {
    case pause, resume, next, previous, addRest, end
    case setDone(SetLog)
    case decide(BreachVerdict, restSeconds: Int?)
    /// A heart-rate reading; `apply`'s time is when it was taken.
    case heart(bpm: Int)
    /// The Watch's own stop check fired at `bpm`; `apply`'s time is when it fired.
    case watchStop(bpm: Int)
}

public enum PlayerPhase: String, Sendable { case leadIn, running, waiting, over, finished }

/// A breach holding the session: asking the coach until `askUntil`, then the device answers; resting until `restUntil`.
public struct HeldBreach: Equatable, Sendable {
    public var breach: Breach
    public var askUntil: Date?
    public var restUntil: Date?
}

/// A session in progress as pure state. Every countdown is an end time, so a run read back resumes by the wall clock.
public struct SessionRun: Equatable, Sendable {
    public static let leadInSeconds = 3
    public static let moreRestSeconds = 15
    public static let coachWaitSeconds = 30
    public static let deviceRestSeconds = 60
    public static let maxBreachAsks = 6
    /// The frozen player's `worthSaving`: with no set kept and less than this done, a session leaves no log.
    public static let worthSavingSeconds: TimeInterval = 60

    public let id: String
    public let ref: SessionRef?
    public let plan: SessionPlan
    public let startedAt: Date
    public private(set) var steps: [PlayerStep]
    public private(set) var step = 0
    public private(set) var phase: PlayerPhase = .leadIn
    public private(set) var endsAt: Date?
    var leftWhenPaused: TimeInterval?
    public private(set) var pausedAt: Date?
    public private(set) var finishedAt: Date?
    var pausedFor: TimeInterval = 0
    public private(set) var held = false
    public private(set) var endedEarly = false
    var cut = false
    var overFrom: TimeInterval?
    var entries: [Int: SetLog] = [:]
    var confirmed: Set<Int> = []
    public private(set) var marks: [StepMark] = []
    public private(set) var breaches: [BreachRecord] = []
    public private(set) var watch: BoundsWatch
    public private(set) var breach: HeldBreach?
    let hrMax: Int?
    let pregnant: Bool
    let hrMeds: Bool
    /// False where the coach cannot be reached: a breach is answered by the device at once.
    public var coachReachable = true
    var asked = 0
    var highs = 0
    var stops = 0
    var restHeldFrom: Date?

    public init(
        id: String, ref: SessionRef?, plan: SessionPlan, startedAt: Date, hrMax: Int? = nil, pregnant: Bool = false,
        hrMeds: Bool = false
    ) {
        self.id = id
        self.ref = ref
        self.plan = plan
        self.startedAt = startedAt
        self.hrMax = hrMax
        self.pregnant = pregnant
        self.hrMeds = hrMeds
        steps = PlayerSteps.of(plan)
        watch = BoundsWatch(
            stopBpm: hrMax.flatMap { Bounds.stopBpm(plan, hrMax: $0, pregnant: pregnant, hrMeds: hrMeds) })
        if steps.isEmpty {
            phase = .finished
            finishedAt = startedAt
        } else {
            enter(0, at: startedAt)
        }
    }

    public var paused: Bool { pausedAt != nil }
    public var finished: Bool { phase == .finished }
    public var current: PlayerStep? { steps.indices.contains(step) ? steps[step] : nil }
    var runsOn: Bool { plan.kind != .snack }
    var lastRunsOn: Bool { runsOn && !finished && step == steps.count - 1 && steps[step].kind == .timed }

    public var outcome: SessionOutcome { finished && !endedEarly && !cut ? .done : .partial }

    public var sets: [SetLog] { confirmed.sorted().compactMap { entries[$0] } }

    /// Since the start, less the time paused; it stops at the finish.
    public func elapsed(at now: Date) -> TimeInterval {
        (finishedAt ?? pausedAt ?? now).timeIntervalSince(startedAt) - pausedFor
    }

    /// Whether `log` has anything to save: a set kept, or a minute done however it finished.
    public func worthSaving(at now: Date) -> Bool { !sets.isEmpty || elapsed(at: now) >= Self.worthSavingSeconds }

    public func remaining(at now: Date) -> TimeInterval? {
        if let leftWhenPaused { return leftWhenPaused }
        guard let endsAt else { return nil }
        return max(0, endsAt.timeIntervalSince(now))
    }

    func ms(_ d: Date) -> Int64 { Int64((d.timeIntervalSince1970 * 1000).rounded(.down)) }

    // MARK: Ops

    public mutating func apply(_ op: SessionOp, at now: Date) {
        tick(now)
        switch op {
        case .pause:
            pause(now)
        case .resume:
            if breach == nil, !held { resumeClock(now) }
        case .next:
            if breach == nil, !finished, !held {
                keepHoldSoFar(now)
                resumeClock(now)
                advance(now)
            }
        case .previous:
            if breach == nil, !finished, !held { previous(now) }
        case .addRest:
            addRest()
        case .end:
            endEarly(now)
        case .setDone(let set):
            setDone(set, now)
        case .decide(let verdict, let rest):
            if let held = breach, held.askUntil != nil { act(verdict, restSeconds: rest, by: .coach, held.breach, now) }
        case .heart(let bpm):
            heart(bpm, now)
        case .watchStop(let bpm):
            if breach == nil, !finished, let b = watch.watchStop(bpm: bpm, atMs: ms(now)) { open(b, now) }
        }
        sync(now)
    }

    /// Moves the clocks on: timers, the coach's wait and a breach's rest.
    public mutating func tick(_ now: Date) {
        if let held = breach {
            if let until = held.askUntil, now >= until { deviceAnswer(held.breach, until) }
            if let until = breach?.restUntil, now >= until {
                breach = nil
                release(until)
            }
        }
        guard !paused else { return }
        while let end = endsAt, now >= end, !finished {
            if phase == .leadIn {
                phase = .running
                endsAt = end.addingTimeInterval(TimeInterval(steps[step].seconds ?? 0))
                watch.began(atMs: ms(end))
            } else if lastRunsOn && phase == .running {
                phase = .over
                endsAt = nil
                overFrom = end.timeIntervalSince(startedAt) - pausedFor
                return
            } else if steps[step].boundsKind == .recovery, watch.judge.restHeld,
                now < end.addingTimeInterval(TimeInterval(Bounds.restExtensionSec))
            {
                restHeldFrom = restHeldFrom ?? end
                return
            } else {
                let extended = restHeldFrom.map { _ in min(now, end.addingTimeInterval(TimeInterval(Bounds.restExtensionSec))) }
                restHeldFrom = nil
                keepHold(step, seconds: steps[step].seconds)
                advance(extended ?? end)
            }
        }
    }

    mutating func heart(_ bpm: Int, _ at: Date) {
        guard !finished else { return }
        let broken = watch.reading(bpm: bpm, atMs: ms(at))
        if restHeldFrom != nil, !watch.judge.restHeld, phase == .running {
            restHeldFrom = nil
            keepHold(step, seconds: steps[step].seconds)
            advance(at)
        }
        if let broken { open(broken, at) }
    }

    mutating func setDone(_ set: SetLog, _ now: Date) {
        if phase == .over {
            advance(now)
            return
        }
        guard phase == .waiting, !paused, steps[step].recordable else { return }
        entries[step] = set
        confirmed.insert(step)
        let broken = watch.setDone(reps: set.reps, kg: set.kg)
        advance(now)
        if let broken { open(broken, now) }
    }

    mutating func pause(_ now: Date) {
        guard !finished, !paused else { return }
        leftWhenPaused = remaining(at: now)
        pausedAt = now
    }

    mutating func resumeClock(_ now: Date) {
        guard let at = pausedAt else { return }
        pausedFor += now.timeIntervalSince(at)
        if let left = leftWhenPaused, endsAt != nil { endsAt = now.addingTimeInterval(left) }
        pausedAt = nil
        leftWhenPaused = nil
    }

    mutating func release(_ now: Date) {
        guard held else { return }
        held = false
        resumeClock(now)
    }

    mutating func previous(_ now: Date) {
        resumeClock(now)
        var i = step - 1
        while i > 0 && steps[i].kind == .rest { i -= 1 }
        enter(max(i, 0), at: now)
        for j in step..<steps.count where steps[j].kind == .timed {
            if confirmed.remove(j) != nil { entries[j] = nil }
        }
    }

    mutating func addRest() {
        guard current?.kind == .rest, phase == .running else { return }
        if let left = leftWhenPaused {
            leftWhenPaused = left + TimeInterval(Self.moreRestSeconds)
        } else {
            endsAt = endsAt?.addingTimeInterval(TimeInterval(Self.moreRestSeconds))
        }
    }

    mutating func endEarly(_ now: Date) {
        guard !finished else { return }
        keepHoldSoFar(now)
        endedEarly = phase != .over
        finish(now)
    }

    mutating func finish(_ now: Date) {
        guard !finished else { return }
        held = false
        breach = nil
        resumeClock(now)
        phase = .finished
        endsAt = nil
        finishedAt = now
    }

    mutating func skipExercise(_ now: Date) {
        guard !finished else { return }
        let slot = steps[step].slot
        keepHoldSoFar(now)
        removeAhead { $0.slot == slot }
        held = false
        resumeClock(now)
        advance(now)
    }

    mutating func toCooldown(_ now: Date) {
        guard !finished else { return }
        if steps[step].place == .cooldown {
            release(now)
            return
        }
        guard steps.dropFirst(step + 1).contains(where: { $0.place == .cooldown }) else {
            endEarly(now)
            return
        }
        keepHoldSoFar(now)
        cut = true
        removeAhead { $0.place != .cooldown }
        held = false
        resumeClock(now)
        advance(now)
    }

    mutating func removeAhead(_ gone: (PlayerStep) -> Bool) {
        let kept = (step + 1..<steps.count).filter { !gone(steps[$0]) }
        var moved: [Int: Int] = [:]
        for (n, i) in kept.enumerated() { moved[i] = step + 1 + n }
        var e: [Int: SetLog] = [:]
        var c: Set<Int> = []
        for i in confirmed {
            guard let to = i <= step ? i : moved[i], let log = entries[i] else { continue }
            e[to] = log
            c.insert(to)
        }
        entries = e
        confirmed = c
        steps = Array(steps[...step]) + kept.map { steps[$0] }
    }

    mutating func keepHold(_ i: Int, seconds: Int?) {
        let s = steps[i]
        guard s.recordable, s.kind == .timed, !confirmed.contains(i), let seconds, seconds >= 1,
            let index = s.stepIndex
        else { return }
        entries[i] = SetLog(step: index, seconds: min(seconds, 3600))
        confirmed.insert(i)
    }

    mutating func keepHoldSoFar(_ now: Date) {
        guard let d = current?.seconds else { return }
        if phase == .over {
            let overBy = overFrom.map { (finishedAt ?? pausedAt ?? now).timeIntervalSince(startedAt) - pausedFor - $0 } ?? 0
            keepHold(step, seconds: d + Int(overBy))
            return
        }
        guard phase == .running else { return }
        keepHold(step, seconds: d - Int((remaining(at: now) ?? 0).rounded(.up)))
    }

    mutating func advance(_ at: Date) {
        if step + 1 >= steps.count {
            phase = .finished
            endsAt = nil
            finishedAt = at
            return
        }
        enter(step + 1, at: at)
    }

    mutating func enter(_ i: Int, at: Date) {
        step = i
        overFrom = nil
        let s = steps[i]
        switch s.kind {
        case .set:
            phase = .waiting
            endsAt = nil
        case .rest:
            phase = .running
            endsAt = at.addingTimeInterval(TimeInterval(s.seconds ?? 0))
        case .timed:
            phase = .leadIn
            endsAt = at.addingTimeInterval(TimeInterval(Self.leadInSeconds))
        }
        watch.enter(
            s.specStep, live(s), round: s.part * 100 + s.round, leadIn: phase == .leadIn, atMs: ms(at))
        guard let k = s.stepIndex else { return }
        let rest = s.kind == .rest
        if let m = marks.last, m.step == k, m.rest == rest { return }
        marks.append(StepMark(step: k, atSec: min(max(Int(at.timeIntervalSince(startedAt)), 0), 86400), rest: rest))
    }

    func live(_ s: PlayerStep) -> LiveBounds {
        Bounds.live(s.block, s.boundsKind, hrMax: hrMax, cardio: s.cardio, pregnant: pregnant, hrMeds: hrMeds)
    }

    mutating func sync(_ now: Date) {
        if paused && !watch.judge.paused { watch.pause(atMs: ms(now)) }
        if !paused && watch.judge.paused { watch.resume(atMs: ms(now)) }
    }

    // MARK: Breaches

    mutating func open(_ b: Breach, _ now: Date) {
        guard breach == nil, !finished else {
            watch.retract(b)
            return
        }
        pause(now)
        held = paused
        if coachReachable && asked < Self.maxBreachAsks {
            asked += 1
            breach = HeldBreach(breach: b, askUntil: now.addingTimeInterval(TimeInterval(Self.coachWaitSeconds)))
        } else {
            breach = HeldBreach(breach: b, askUntil: now)
            deviceAnswer(b, now)
        }
    }

    /// The device's own answer: above the range rests a minute and the second time goes to the cool-down; over the
    /// stop ceiling goes to the cool-down and the second time ends; anything else carries on.
    mutating func deviceAnswer(_ b: Breach, _ now: Date) {
        switch b.kind {
        case .hrHigh:
            highs += 1
            act(highs == 1 ? .rest : .cooldown, restSeconds: Self.deviceRestSeconds, by: .device, b, now)
        case .hrStop:
            stops += 1
            act(stops == 1 ? .cooldown : .end, restSeconds: nil, by: .device, b, now)
        default:
            act(.carryOn, restSeconds: nil, by: .device, b, now)
        }
    }

    mutating func act(_ verdict: BreachVerdict, restSeconds: Int?, by: BreachBy, _ b: Breach, _ now: Date) {
        var verdict = verdict
        if b.kind == .hrStop && (verdict == .carryOn || verdict == .push) { verdict = .cooldown }
        if breaches.count < BreachRecord.maxPerLog {
            breaches.append(BreachRecord(kind: b.kind, step: b.step, value: Bounds.out(b.value), verdict: verdict, by: by))
        }
        switch verdict {
        case .rest:
            breach = HeldBreach(
                breach: b, restUntil: now.addingTimeInterval(TimeInterval(restSeconds ?? Self.deviceRestSeconds)))
            return
        case .carryOn, .ease, .push:
            watch.loosen(b)
            release(now)
        case .skip:
            skipExercise(now)
        case .cooldown:
            toCooldown(now)
        case .end:
            endEarly(now)
        }
        breach = nil
    }

    // MARK: Faces

    /// What the Watch and the Live Activity show now.
    public func cue(at now: Date) -> TrainCue? {
        guard !finished, let s = current else { return nil }
        let n = ms(now)
        if let held = breach {
            if let until = held.restUntil {
                return TrainCue.make(
                    n: n, title: "Rest", endsAtMs: ms(until), totalSeconds: nil, step: "breach")
            }
            return TrainCue.make(n: n, title: Self.breachTitle(held.breach.kind), paused: true, step: "breach")
        }
        let hr = watch.bounds?.hr
        let left = paused ? remaining(at: now).map { Int32($0.rounded(.up)) } : nil
        let title = s.kind == .rest ? "Rest" : Self.stepName(s.block)
        let label = [s.section.isEmpty ? nil : s.section, s.side.map { "Side \($0) of 2" }].compactMap { $0 }
            .joined(separator: " · ")
        let ends: Int64? = endsAt.map { ms(phase == .leadIn ? $0.addingTimeInterval(TimeInterval(s.seconds ?? 0)) : $0) }
        return TrainCue.make(
            n: n, title: title, label: label.isEmpty ? nil : label, endsAtMs: paused ? nil : ends,
            secondsLeft: left, totalSeconds: s.seconds.map { Int32($0) },
            set: s.kind == .rest ? nil : s.set.map { Int32($0) }, sets: s.kind == .rest ? nil : s.sets.map { Int32($0) },
            bpmLow: hr?.low.map { Int32($0) }, bpmHigh: hr?.high.map { Int32($0) },
            next: steps.indices.contains(step + 1) ? (steps[step + 1].kind == .rest ? "Rest" : Self.stepName(steps[step + 1].block)) : nil,
            paused: paused, step: "\(s.specStep)")
    }

    static func breachTitle(_ kind: BreachKind) -> String {
        switch kind {
        case .hrStop: "Over your limit"
        case .hrHigh: "Heart rate high"
        case .hrLow: "Heart rate low"
        case .kgHigh: "Heavier than planned"
        case .kgLow: "Lighter than planned"
        case .repsHigh: "More reps than planned"
        case .repsLow: "Fewer reps than planned"
        }
    }

    static func stepName(_ b: Block) -> String {
        b.sets == nil ? b.name : b.name.replacing(/\s+\d+×.*$/, with: "")
    }

    /// The log `session.end` saves, as the frozen `loggedRun` writes it: logged when the run finished, with the plan
    /// as served. Nil while nothing is worth saving.
    public func log(outcome: SessionOutcome, at now: Date, zone: TimeZone) -> SessionLog? {
        guard worthSaving(at: now) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let c = calendar.dateComponents([.year, .month, .day], from: startedAt)
        let day = ref?.day ?? String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
        var timeline = marks
        if timeline.count > StepMark.maxPerLog {
            var work: [StepMark] = []
            for m in marks where !m.rest && work.last?.step != m.step { work.append(m) }
            timeline = Array(work.prefix(StepMark.maxPerLog))
        }
        return SessionLog(
            id: id, sessionKey: plan.key, plannedFor: day, outcome: outcome, loggedAtMs: ms(finishedAt ?? now),
            zone: zone.identifier, served: snapshotOf(plan), ref: ref?.description,
            results: Array(sets.prefix(SetLog.maxPerLog)), breaches: breaches, startedAtMs: ms(startedAt), timeline: timeline)
    }
}
