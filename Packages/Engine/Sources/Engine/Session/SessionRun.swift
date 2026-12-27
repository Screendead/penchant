import Foundation
import Store
import Wire

/// A change to a running session, from the player, the Watch, the Live Activity, an intent or the coach.
public enum SessionOp: Equatable, Sendable {
    case pause, resume, next, previous, addRest, end
    case setDone(SetLog)
    /// The reps and load of the set at a player step: one still to do keeps them until Done, one done is corrected.
    case fill(at: Int, SetLog)
    /// "I didn't do this set": a set done leaves the log until it is filled again.
    case strike(at: Int)
    /// The coach's answer to a breach; ignored once nobody is waiting for it. `edited`: a change to what is ahead came
    /// with it.
    case decide(BreachVerdict, why: String, restSeconds: Int?, edited: Bool)
    /// The coach gave no answer.
    case noAnswer
    /// The breach panel's one button: do what was decided, end a rest, correct the number.
    case act
    /// "It's right": no need to wait out the seconds to correct it.
    case keepNumber
    /// A heart-rate reading; `apply`'s time is when it was taken.
    case heart(bpm: Int)
    /// The Watch's own stop check fired at `bpm`; `apply`'s time is when it fired.
    case watchStop(bpm: Int)
    /// The Watch's own average and peak, as its workout ended.
    case heartEnded(avg: Int?, peak: Int?)
    /// What a coach will answer from now on. One being asked about when it stops is the device's to answer.
    case coach(CoachReach)
    /// The coach changed what is ahead in this session.
    case revise(SessionPlan)
}

public enum PlayerPhase: String, Sendable { case leadIn, running, waiting, over, finished }

/// What the coach can be asked while a session runs.
public enum CoachReach: String, Sendable {
    case open
    /// It is not sent the heart rate, so it is asked about loads and reps alone.
    case withoutHeart
    case closed
}

/// A set the run holds as done: `at` is its player step.
public struct DoneSet: Equatable, Sendable {
    public var at: Int
    public var log: SetLog
    /// The person then said they did not do it.
    public var struck: Bool
}

/// A session in progress as pure state. Every countdown is an end time, so a run read back resumes by the wall clock.
public struct SessionRun: Equatable, Sendable {
    public static let leadInSeconds = 3
    public static let moreRestSeconds = 15
    public static let coachWaitSeconds = 30
    /// How long "Wrong number? Fix it" waits before the breach goes on.
    public static let fixSeconds = 8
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
    public internal(set) var held = false
    public private(set) var endedEarly = false
    var cut = false
    var overFrom: TimeInterval?
    var entries: [Int: SetLog] = [:]
    var confirmed: Set<Int> = []
    var struck: Set<Int> = []
    public private(set) var marks: [StepMark] = []
    public internal(set) var breaches: [BreachRecord] = []
    public internal(set) var watch: BoundsWatch
    public internal(set) var breach: HeldBreach?
    /// The set to correct after "Wrong number? Fix it", until the session moves on from where it was.
    public internal(set) var fixing: Int?
    var fixedAt: Int?
    /// A stop the Watch reported under another breach's panel: the next one, once that has closed.
    var stopWaiting: Int?
    public let hrMax: Int?
    public let pregnant: Bool
    public let hrMeds: Bool
    /// Last time's sets by exercise, which a set starts from.
    public let lastDone: [String: LastDone]
    public let inPounds: Bool
    /// The loads the person's kit can make, by kind; a kind with no entry was never set up, and takes any load.
    public let loads: [LoadKind: [Double]]
    /// A breach holds the session only for a coach that will answer; with none the device answers at once.
    public var coach = CoachReach.closed
    /// The owed session this one stands in for, a `SessionRef`'s text.
    public var makesUp: String?
    public private(set) var heart = HeartTally()
    var asked = 0
    var highs = 0
    var stops = 0
    var restHeldFrom: Date?

    public init(
        id: String, ref: SessionRef?, plan: SessionPlan, startedAt: Date, hrMax: Int? = nil, pregnant: Bool = false,
        hrMeds: Bool = false, lastDone: [String: LastDone] = [:], inPounds: Bool = false,
        loads: [LoadKind: [Double]] = [:]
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
        self.loads = loads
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

    public var sets: [SetLog] { doneSets.filter { !$0.struck }.map(\.log) }

    /// Every set and hold done so far, oldest first, those then struck marked.
    public var doneSets: [DoneSet] {
        confirmed.sorted().compactMap { i in entries[i].map { DoneSet(at: i, log: $0, struck: struck.contains(i)) } }
    }

    /// How long the last step has run past its planned time, less pauses; nil unless it has.
    public func overBy(at now: Date) -> TimeInterval? { overFrom.map { max(0, elapsed(at: now) - $0) } }

    /// The share of a timed step or rest gone, 0 to 1; 0 in the lead-in and at a set.
    public func stepDone(at now: Date) -> Double {
        if phase == .over { return 1 }
        guard phase == .running, let whole = current?.seconds, let left = remaining(at: now) else { return 0 }
        return whole == 0 ? 1 : min(1, max(0, 1 - left / Double(whole)))
    }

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

    /// The coach changed this session while it runs: the steps done stay as they were asked for, and the rest come from
    /// `next`, from the first at or after where the run is. The step under way keeps its clock unless it changed. What was
    /// filled in for a step still ahead goes, and so do the sets done of an exercise that was swapped: they would read as
    /// the new one's.
    mutating func revise(_ next: SessionPlan, _ now: Date) {
        guard !finished, let here = current else { return }
        let ahead = PlayerSteps.of(next)
        let was = Dictionary(steps.compactMap { s in s.stepIndex.map { ($0, s.block.variant) } }) { a, _ in a }
        let swapped = Set(ahead.compactMap { s in s.stepIndex.flatMap { k in was[k].flatMap { $0 != s.block.variant ? k : nil } } })
        entries = entries.filter { i, set in !(i >= step && !confirmed.contains(i)) && !swapped.contains(set.step) }
        confirmed = confirmed.filter { entries[$0] != nil }
        struck = struck.filter { entries[$0] != nil }
        plan = next
        guard let from = ahead.firstIndex(where: { !($0.order.lexicographicallyPrecedes(here.order)) }) else {
            steps = Array(steps[...step])
            return finish(now)
        }
        steps = Array(steps[..<step] + ahead[from...])
        let same = steps[step].order == here.order && steps[step].kind == here.kind && steps[step].seconds == here.seconds
            && (here.kind == .rest || steps[step].block == here.block)
        if same { return watch.rangeMoved(live(steps[step])) }
        enter(step, at: now)
        if paused { leftWhenPaused = endsAt?.timeIntervalSince(now) }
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
            if let held = breach { endAtBreach(held, now) }
            endEarly(now)
        case .setDone(let set):
            setDone(set, now)
        case .fill(let i, let set):
            guard steps.indices.contains(i), steps[i].kind == .set, steps[i].recordable else { break }
            entries[i] = SetLog(step: set.step, reps: set.reps.map { min(max($0, 0), 500) }, kg: set.kg)
            struck.remove(i)
        case .strike(let i):
            if confirmed.contains(i) { struck.insert(i) }
        case .decide(let verdict, let why, let rest, let edited):
            guard breach?.asking == true else { break }
            breach?.edited = edited
            decided(verdict, by: .coach, why: why, rest: rest, now)
        case .noAnswer:
            if breach?.asking == true { deviceAnswer(.unreachable, now) }
        case .act:
            act(now)
        case .keepNumber:
            if breach?.stage == .fixing { toCoach(now) }
        case .heart(let bpm):
            heart(bpm, now)
        case .watchStop(let bpm):
            guard !finished else { break }
            if let held = breach {
                if held.breach.kind != .hrStop { stopWaiting = stopWaiting ?? bpm }
            } else if let b = watch.watchStop(bpm: bpm, atMs: ms(now)) {
                open(b, now)
            }
        case .heartEnded(let avg, let peak):
            heart.ended(avg: avg, peak: peak)
        case .coach(let reach):
            coach = reach
            if reach == .closed, breach?.asking == true { deviceAnswer(.unreachable, now) }
        case .revise(let next):
            revise(next, now)
        }
        settle(now)
        sync(now)
    }

    /// What the clock alone does by `now`, with no op.
    public mutating func pass(at now: Date) {
        tick(now)
        settle(now)
        sync(now)
    }

    /// When the clock alone next changes what is shown: a step's or a move's end, a breach's rest or the coach's wait.
    public func nextChange(after now: Date) -> Date? {
        if let held = breach { return held.until }
        guard !paused, let endsAt else { return nil }
        guard phase == .running, let left = move(at: now)?.left else { return endsAt }
        return min(endsAt, now.addingTimeInterval(left))
    }

    /// When the last three seconds of the countdown under way next tick; nil with nothing counting down.
    public func nextTick(after now: Date) -> Date? {
        guard breach == nil, !paused, let endsAt, phase == .leadIn || phase == .running else { return nil }
        return (1...3).reversed().map { endsAt.addingTimeInterval(-Double($0)) }.first { $0 > now }
    }

    /// 3, 2 or 1 in the last seconds of a rest, a timed step or a get-ready.
    public func ticking(at now: Date) -> Int? {
        guard breach == nil, !paused, phase == .leadIn || phase == .running, let left = remaining(at: now), left > 0
        else { return nil }
        let second = Int(left.rounded(.up))
        return second <= 3 ? second : nil
    }

    /// Moves the clocks on: timers, the coach's wait and a breach's rest.
    mutating func tick(_ now: Date) {
        while let held = breach, let until = held.until, now >= until {
            switch held.stage {
            case .fixing: toCoach(until)
            case .asking: deviceAnswer(.unreachable, until)
            case .resting, .verdict, .ended:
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
        let at = step
        entries[at] = set
        confirmed.insert(at)
        struck.remove(at)
        let broken = watch.setDone(reps: set.reps, kg: set.kg)
        advance(now)
        if let broken { open(broken, now, set: at) }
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
            struck.remove(j)
        }
    }

    /// What waited for where the run now is: a corrected set judged again, then a stop from the Watch.
    private mutating func settle(_ now: Date) {
        judgeFixed(now)
        if let bpm = stopWaiting, breach == nil {
            stopWaiting = nil
            if !finished, let b = watch.watchStop(bpm: bpm, atMs: ms(now)) { open(b, now) }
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
        struck = Set(struck.compactMap { $0 <= step ? $0 : moved[$0] })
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

    // MARK: The log

    /// The log `session.end` saves, as the frozen `loggedRun` writes it: logged when the run finished, with the plan
    /// as served. Nil while nothing is worth saving.
    public func log(outcome: SessionOutcome, at now: Date, zone: TimeZone) -> SessionLog? {
        guard worthSaving(at: now) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let c = calendar.dateComponents([.year, .month, .day], from: startedAt)
        let day = ref?.day ?? makesUp.flatMap { SessionRef.parse(.string($0))?.day } ?? String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
        var timeline = marks
        if timeline.count > StepMark.maxPerLog {
            var work: [StepMark] = []
            for m in marks where !m.rest && work.last?.step != m.step { work.append(m) }
            timeline = Array(work.prefix(StepMark.maxPerLog))
        }
        return SessionLog(
            id: id, sessionKey: plan.key, plannedFor: day, outcome: outcome, loggedAtMs: ms(finishedAt ?? now),
            zone: zone.identifier, served: snapshotOf(plan), ref: ref?.description,
            makesUp: makesUp, results: Array(sets.prefix(SetLog.maxPerLog)), heart: heart.summary, breaches: breaches, startedAtMs: ms(startedAt),
            timeline: timeline)
    }
}
