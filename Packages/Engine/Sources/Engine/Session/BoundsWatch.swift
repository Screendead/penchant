import Foundation
import Store
import Wire

/// A bound broken while a session runs: bpm for a heart kind, kilograms for a load, reps for a count.
public struct Breach: Equatable, Sendable {
    public var kind: BreachKind
    /// The step's index in the served snapshot.
    public var step: Int
    public var value: Double
    public var low: Double?
    public var high: Double?
    /// Breaches this session, this one included.
    public var count: Int
    public var outsideMs: Int64?
}

/// The session watched against its bounds: the one heart judge, and each confirmed set's load and reps. Each step
/// and kind breaks at most once a session; the stop ceiling breaks again once the judge re-arms.
public struct BoundsWatch: Equatable, Sendable {
    struct Key: Hashable, Sendable {
        var step: Int
        var kind: BreachKind
    }

    public let stopBpm: Int?
    public private(set) var judge: HeartJudge
    public private(set) var step: Int?
    var round = 1
    var entered: LiveBounds?
    var fired: Set<Key> = []
    var loose: [Key: Double] = [:]
    public private(set) var count = 0

    public init(stopBpm: Int?) {
        self.stopBpm = stopBpm
        judge = HeartJudge(bounds: HeartBounds(ceiling: stopBpm.map { Int32($0) }))
    }

    /// The current step's bounds as judged now: those it entered with, widened by each carry on.
    public var bounds: LiveBounds? { entered.map { b in step.map { widened($0, b) } ?? b } }

    func widened(_ step: Int, _ b: LiveBounds) -> LiveBounds {
        func widen(_ r: BoundRange?, _ over: BreachKind, _ under: BreachKind) -> BoundRange? {
            guard var r else { return nil }
            if let v = loose[Key(step: step, kind: over)], let h = r.high, v > h { r.high = v }
            if let v = loose[Key(step: step, kind: under)], let l = r.low, v < l { r.low = v }
            return r
        }
        return LiveBounds(
            kind: b.kind, hr: widen(b.hr, .hrHigh, .hrLow), kg: widen(b.kg, .kgHigh, .kgLow),
            reps: widen(b.reps, .repsHigh, .repsLow))
    }

    /// A step begins. A strength exercise is one stretch across its sets and rests: the same step and round again
    /// does not start it over.
    public mutating func enter(_ step: Int, _ bounds: LiveBounds, round: Int = 1, leadIn: Bool = false, atMs: Int64) {
        let carriesOn = step == self.step && round == self.round && bounds.kind == .strength
            && entered?.kind == .strength
        self.step = step
        self.round = round
        entered = bounds
        let heart = widened(step, bounds).heart(ceiling: stopBpm)
        if carriesOn {
            judge.bounds = heart
        } else {
            judge.enter(heart, atMs: atMs, leadIn: leadIn)
        }
    }

    public mutating func began(atMs: Int64) { judge.began(atMs: atMs) }

    public mutating func rangeMoved(_ bounds: LiveBounds) {
        entered = bounds
        if let step { judge.moveRange(widened(step, bounds).heart(ceiling: stopBpm)) }
    }

    public mutating func pause(atMs: Int64) { judge.pause(atMs: atMs) }
    public mutating func resume(atMs: Int64) { judge.resume(atMs: atMs) }

    /// Carry on: the broken bound moves out to what was measured, for that step, for the rest of the session.
    public mutating func loosen(_ breach: Breach) {
        guard breach.kind != .hrStop else { return }
        loose[Key(step: breach.step, kind: breach.kind)] = breach.value
        if let step, let entered { judge.moveRange(widened(step, entered).heart(ceiling: stopBpm)) }
    }

    /// The breach never happened (a number entered wrong): its step and kind can break again, and it is not counted.
    public mutating func retract(_ breach: Breach) {
        if fired.remove(Key(step: breach.step, kind: breach.kind)) != nil && count > 0 { count -= 1 }
    }

    public mutating func reading(bpm: Int, atMs: Int64) -> Breach? {
        guard let fire = judge.read(bpm: Int32(clamping: bpm), atMs: atMs) else { return nil }
        switch fire.verdict {
        case .stop:
            return self.fire(
                .hrStop, step ?? 0, value: Double(fire.mean), high: stopBpm.map(Double.init), outsideMs: fire.outsideMs)
        case .above, .below:
            guard let step, let r = bounds?.hr else { return nil }
            let kind: BreachKind = fire.verdict == .above ? .hrHigh : .hrLow
            if fired.contains(Key(step: step, kind: kind)) { return nil }
            return self.fire(kind, step, value: Double(fire.mean), low: r.low, high: r.high, outsideMs: fire.outsideMs)
        case .within:
            return nil
        }
    }

    /// The Watch's own stop: the same stop as this side's, whichever says it first.
    public mutating func watchStop(bpm: Int, atMs: Int64?) -> Breach? {
        guard judge.otherStop(atMs: atMs) else { return nil }
        return fire(.hrStop, step ?? 0, value: Double(bpm), high: stopBpm.map(Double.init))
    }

    /// A set confirmed. A load outside its range is said before a rep count outside its own: the load is usually why.
    public mutating func setDone(reps: Int?, kg: Double?) -> Breach? {
        guard let step, let entered else { return nil }
        return setDone(at: step, entered, reps: reps, kg: kg)
    }

    public mutating func setDone(at step: Int, _ bounds: LiveBounds, reps: Int?, kg: Double?) -> Breach? {
        let b = widened(step, bounds)
        func check(_ v: Double?, _ r: BoundRange?, _ over: BreachKind, _ under: BreachKind) -> (BreachKind, Double, BoundRange)? {
            guard let v, let r else { return nil }
            let kind: BreachKind? = r.high.map { v > $0 } == true ? over : r.low.map { v < $0 } == true ? under : nil
            guard let kind, !fired.contains(Key(step: step, kind: kind)) else { return nil }
            return (kind, v, r)
        }
        guard let (kind, v, r) = check(kg, b.kg, .kgHigh, .kgLow)
            ?? check(reps.map(Double.init), b.reps, .repsHigh, .repsLow)
        else { return nil }
        return fire(kind, step, value: v, low: r.low, high: r.high)
    }

    mutating func fire(
        _ kind: BreachKind, _ step: Int, value: Double, low: Double? = nil, high: Double? = nil, outsideMs: Int64? = nil
    ) -> Breach {
        if kind != .hrStop { fired.insert(Key(step: step, kind: kind)) }
        count += 1
        return Breach(kind: kind, step: step, value: value, low: low, high: high, count: count, outsideMs: outsideMs)
    }
}
