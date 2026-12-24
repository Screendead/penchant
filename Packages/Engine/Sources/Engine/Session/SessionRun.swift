import Foundation
import Store
import Wire

/// A change to a running session, from the player, the Watch, the Live Activity, an intent or the coach.
public enum SessionOp: Equatable, Sendable {
    case pause, resume, next, previous, addRest, end
    case setDone(SetLog)
    /// The coach's answer to a breach; ignored once nobody is waiting for it.
    case decide(BreachVerdict, restSeconds: Int?)
    /// The person's own answer, at any point of a breach. It stands, over the stop ceiling too.
    case answer(BreachVerdict)
    /// A heart-rate reading; `apply`'s time is when it was taken.
    case heart(bpm: Int)
    /// The Watch's own stop check fired at `bpm`; `apply`'s time is when it fired.
    case watchStop(bpm: Int)
    /// The Watch's own average and peak, as its workout ended.
    case heartEnded(avg: Int?, peak: Int?)
    /// Whether a coach will answer a breach from now on. One being asked about when it stops is the device's to answer.
    case coach(reachable: Bool)
    /// The coach changed what is ahead in this session.
    case revise(SessionPlan)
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
    public private(set) var plan: SessionPlan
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
    public let hrMax: Int?
    public let pregnant: Bool
    public let hrMeds: Bool
    /// Last time's sets by exercise, which a set starts from.
    public let lastDone: [String: LastDone]
    public let inPounds: Bool
    /// True only while a coach will answer: a breach holds the session for one, and with none the device answers at once.
    public var coachReachable = false
    public private(set) var heart = HeartTally()
    var asked = 0
    var highs = 0
    var stops = 0
    var restHeldFrom: Date?

    public init(
        id: String, ref: SessionRef?, plan: SessionPlan, startedAt: Date, hrMax: Int? = nil, pregnant: Bool = false,
        hrMeds: Bool = false, lastDone: [String: LastDone] = [:], inPounds: Bool = false
    ) {
        self.id = id
        self.ref = ref
        self.plan = plan
        self.startedAt = startedAt
        self.hrMax = hrMax
        self.pregnant = pregnant
        self.hrMeds = hrMeds
        self.lastDone = lastDone
        self.inPounds = inPounds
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

    /// The coach changed this session while it runs: what is ahead takes the new plan, and a step done stays as it was
    /// asked for. Refused, and the plan kept, when the new one does not begin with the steps already done.
    mutating func revise(_ next: SessionPlan) {
        let ahead = PlayerSteps.of(next)
        guard ahead.count > step, zip(steps, ahead).prefix(step).allSatisfy({ $0.kind == $1.kind && $0.stepIndex == $1.stepIndex }),
            ahead[step].kind == steps[step].kind, ahead[step].stepIndex == steps[step].stepIndex
        else { return }
        steps = Array(steps.prefix(step) + ahead.dropFirst(step))
        plan = next
    }

    // MARK: Ops

    public mutating func apply(_ op: SessionOp, at now: Date) {
        tick(now)
        switch op {
        case .pause:
            pause(now)
        case .resume:
            if breach == nil, !held { resumeClock(now) }
        case .next:
            if breach == nil, !finished, !held, !turn(by: 1, now) {
                keepHoldSoFar(now)
                resumeClock(now)
                advance(now)
            }
        case .previous:
            if breach == nil, !finished, !held, !turn(by: -1, now) { previous(now) }
        case .addRest:
            addRest()
        case .end:
            endEarly(now)
        case .setDone(let set):
            setDone(set, now)
        case .decide(let verdict, let rest):
            if let held = breach, held.askUntil != nil { act(verdict, restSeconds: rest, by: .coach, held.breach, now) }
        case .answer(let verdict):
            if let held = breach { answered(verdict, held, now) }
        case .heart(let bpm):
            heart(bpm, now)
        case .watchStop(let bpm):
            if breach == nil, !finished, let b = watch.watchStop(bpm: bpm, atMs: ms(now)) { open(b, now) }
        case .heartEnded(let avg, let peak):
            heart.ended(avg: avg, peak: peak)
        case .coach(let reachable):
            coachReachable = reachable
            if !reachable, let held = breach, held.askUntil != nil, held.restUntil == nil { deviceAnswer(held.breach, now) }
        case .revise(let next):
            revise(next)
        }
        sync(now)
    }

    /// What the clock alone does by `now`, with no op.
    public mutating func pass(at now: Date) {
        tick(now)
        sync(now)
    }

    /// When the clock alone next changes what is shown: a step's or a move's end, a breach's rest or the coach's wait.
    public func nextChange(after now: Date) -> Date? {
        if let held = breach { return held.askUntil ?? held.restUntil }
        guard !paused, let endsAt else { return nil }
        guard phase == .running, let left = move(at: now)?.left else { return endsAt }
        return min(endsAt, now.addingTimeInterval(left))
    }

    /// Moves the clocks on: timers, the coach's wait and a breach's rest.
    mutating func tick(_ now: Date) {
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
        let range = current?.kind == .rest ? nil : watch.bounds?.hr
        heart.take(bpm, at: at, startedAt: startedAt, low: range?.low.map { Int($0) }, high: range?.high.map { Int($0) })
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

    /// To the move after or before this one inside a step that has several, as a warm-up does. False when there is none.
    private mutating func turn(by way: Int, _ now: Date) -> Bool {
        guard let s = current, let total = s.seconds, let at = move(at: now)?.index else { return false }
        let lengths = Self.moveLengths(s)
        guard lengths.indices.contains(at + way) else { return false }
        resumeClock(now)
        if phase == .leadIn { watch.began(atMs: ms(now)) }
        phase = .running
        endsAt = now.addingTimeInterval(TimeInterval(total - lengths[..<(at + way)].reduce(0, +)))
        return true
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
        Bounds.live(s.block, s.boundsKind, coach: s.block.bounds, hrMax: hrMax, cardio: s.cardio, pregnant: pregnant, hrMeds: hrMeds)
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

    /// The log keeps who answered as the coach or the device: a person's answer replaces the device's own.
    mutating func answered(_ verdict: BreachVerdict, _ held: HeldBreach, _ now: Date) {
        if held.restUntil != nil {
            breach = nil
            watch.loosen(held.breach)
            verdict == .end ? endEarly(now) : verdict == .cooldown ? toCooldown(now) : release(now)
        } else {
            act(verdict, restSeconds: nil, by: .device, held.breach, now, byPerson: true)
        }
    }

    mutating func act(
        _ verdict: BreachVerdict, restSeconds: Int?, by: BreachBy, _ b: Breach, _ now: Date, byPerson: Bool = false
    ) {
        var verdict = verdict
        if b.kind == .hrStop, !byPerson, verdict == .carryOn || verdict == .push { verdict = .cooldown }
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

    // MARK: The log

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
            results: Array(sets.prefix(SetLog.maxPerLog)), heart: heart.summary, breaches: breaches, startedAtMs: ms(startedAt),
            timeline: timeline)
    }
}
