import Foundation
import Store

/// Why the device answered a breach itself.
public enum NoCoach: String, Sendable {
    /// No coach can be called from here, or it did not answer in time.
    case unreachable
    /// A heart rate the coach may not be sent.
    case notShared
    /// Past the session's `maxBreachAsks`.
    case tooMany

    public var words: String {
        switch self {
        case .unreachable: "Your coach couldn’t be reached"
        case .notShared: "Your coach isn’t sent your heart rate"
        case .tooMany: "Your coach has answered six times this session"
        }
    }
}

/// Where a verdict to go to the cool-down leads from here.
public enum CoolNext: Sendable { case cooldown, carryOn, end }

/// A breach holding the session, from the panel opening to its one button.
public struct HeldBreach: Equatable, Sendable {
    public enum Stage: String, Sendable {
        /// A load or a rep count: a few seconds to say the number was wrong.
        case fixing
        /// Waiting for the coach.
        case asking
        /// Decided, and waiting for the person's tap.
        case verdict
        /// A rest counting down; the session goes on at its end.
        case resting
        /// The session has been ended.
        case ended
    }

    public var breach: Breach
    public var stage: Stage
    /// When the fixing seconds, the coach's wait or the rest run out.
    public var until: Date?
    /// How long that wait is in all.
    public var seconds: Int?
    public var verdict: BreachVerdict?
    public var by: BreachBy?
    public var why: String?
    public var noCoach: NoCoach?
    /// The coach changed what is ahead with its verdict, which moves the range instead of a carry on.
    public var edited = false
    /// The player step of the set that broke it.
    var set: Int?

    public var asking: Bool { stage == .asking }
    public var restUntil: Date? { stage == .resting ? until : nil }

    init(_ breach: Breach, _ stage: Stage, set: Int?) {
        self.breach = breach
        self.stage = stage
        self.set = set
    }
}

extension SessionRun {
    /// The device's own answer and its one reason: above the range rests a minute and the second time goes to the
    /// cool-down; over the stop ceiling goes to the cool-down and the second time ends; anything else carries on.
    mutating func deviceSays(_ kind: BreachKind) -> (verdict: BreachVerdict, rest: Int?, why: String) {
        switch kind {
        case .hrHigh:
            highs += 1
            return highs == 1
                ? (.rest, Self.deviceRestSeconds, "Your heart rate stayed above this step’s range. Rest a minute, then go on a little easier.")
                : (.cooldown, nil, "Above your range twice this session. That’s the hard work done for today.")
        case .hrStop:
            stops += 1
            return stops == 1
                ? (.cooldown, nil, "Your heart rate held over your limit for the session. Easy from here.")
                : (.end, nil, "Over your limit a second time. That’s enough for today.")
        case .hrLow:
            return (.carryOn, nil, "Under this step’s range. Pick it up if it feels easy; if it already feels right, carry on.")
        case .kgHigh:
            return (.carryOn, nil, "Heavier than planned. Carry on if the set felt right; your coach sees the load afterwards.")
        case .kgLow: return (.carryOn, nil, "Lighter than planned. Carry on; your coach sees the load afterwards.")
        case .repsHigh: return (.carryOn, nil, "More reps than planned. Carry on; your coach sees the count afterwards.")
        case .repsLow: return (.carryOn, nil, "Fewer reps than planned. Take the whole rest before the next set.")
        }
    }

    public var coolNext: CoolNext {
        if current?.place == .cooldown { return .carryOn }
        return steps.dropFirst(step + 1).contains { $0.place == .cooldown } ? .cooldown : .end
    }

    // MARK: Opening

    mutating func open(_ b: Breach, _ now: Date, set: Int? = nil, fixable: Bool = true) {
        guard breach == nil, !finished else {
            watch.retract(b)
            return
        }
        pause(now)
        held = paused
        if set != nil, fixable {
            breach = HeldBreach(b, .fixing, set: set)
            wait(Self.fixSeconds, now)
        } else {
            breach = HeldBreach(b, .asking, set: set)
            toCoach(now)
        }
    }

    private mutating func wait(_ seconds: Int, _ now: Date) {
        breach?.seconds = seconds
        breach?.until = now.addingTimeInterval(TimeInterval(seconds))
    }

    mutating func toCoach(_ now: Date) {
        guard let b = breach?.breach else { return }
        let heart = b.kind.isHeart
        let no: NoCoach? =
            coach == .closed ? .unreachable : heart && coach == .withoutHeart ? .notShared : asked >= Self.maxBreachAsks ? .tooMany : nil
        if let no { return deviceAnswer(no, now) }
        asked += 1
        breach?.stage = .asking
        wait(Self.coachWaitSeconds, now)
    }

    mutating func deviceAnswer(_ no: NoCoach, _ now: Date) {
        guard let b = breach?.breach else { return }
        breach?.noCoach = no
        let own = deviceSays(b.kind)
        decided(own.verdict, by: .device, why: own.why, rest: own.rest, now)
    }

    mutating func decided(_ verdict: BreachVerdict, by: BreachBy, why: String, rest: Int?, _ now: Date) {
        guard var held = breach else { return }
        // A coach that lets a stop go by is not taken at its word.
        let verdict = held.breach.kind == .hrStop && (verdict == .carryOn || verdict == .push) ? .cooldown : verdict
        held.verdict = verdict
        held.by = by
        held.why = why
        held.until = nil
        held.seconds = nil
        breach = held
        record(held.breach, verdict, by)
        switch verdict {
        case .rest:
            breach?.stage = .resting
            wait(rest ?? Self.deviceRestSeconds, now)
        case .end:
            endEarly(now)
            held.stage = .ended
            breach = held
        case .carryOn, .ease, .push, .skip, .cooldown: breach?.stage = .verdict
        }
    }

    private mutating func record(_ b: Breach, _ verdict: BreachVerdict, _ by: BreachBy) {
        guard breaches.count < BreachRecord.maxPerLog else { return }
        breaches.append(BreachRecord(kind: b.kind, step: b.step, value: Bounds.out(b.value), verdict: verdict, by: by))
    }

    // MARK: The person's part

    /// The panel's one button.
    mutating func act(_ now: Date) {
        guard let held = breach else { return }
        switch held.stage {
        case .fixing: fixNumber(now)
        case .asking: break
        case .resting:
            breach = nil
            release(now)
        case .ended: breach = nil
        case .verdict:
            breach = nil
            switch held.verdict {
            case .skip: skipExercise(now)
            case .cooldown: toCooldown(now)
            case .ease, .push:
                if !held.edited { watch.loosen(held.breach) }
                release(now)
            default:
                watch.loosen(held.breach)
                release(now)
            }
        }
    }

    /// "Wrong number? Fix it": the breach is void, and the set is judged once more, as corrected, when the session moves on.
    mutating func fixNumber(_ now: Date) {
        guard let held = breach, held.stage == .fixing else { return }
        breach = nil
        watch.retract(held.breach)
        fixing = held.set
        fixedAt = step
        release(now)
    }

    mutating func judgeFixed(_ now: Date) {
        guard let i = fixing, step != fixedAt || finished else { return }
        fixing = nil
        guard steps.indices.contains(i), confirmed.contains(i), !struck.contains(i), let set = entries[i] else { return }
        if let broken = watch.setDone(at: steps[i].specStep, live(steps[i]), reps: set.reps, kg: set.kg) {
            open(broken, now, set: i, fixable: false)
        }
    }

    /// Ended at a breach: with nobody having decided yet, the log still says how it closed.
    mutating func endAtBreach(_ held: HeldBreach, _ now: Date) {
        if held.verdict == nil { record(held.breach, .end, .device) }
        breach = nil
    }
}
