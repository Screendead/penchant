import Foundation
import Store
import Wire

/// A low end, a high end or both.
public struct BoundRange: Equatable, Sendable {
    public var low: Double?
    public var high: Double?
    public init(low: Double? = nil, high: Double? = nil) {
        self.low = low
        self.high = high
    }

    public func holds(_ v: Double) -> Bool { (low.map { v >= $0 } ?? true) && (high.map { v <= $0 } ?? true) }
}

/// What one step is held to: heart rate in whole percent of the maximum, a strength step's load in kilograms and reps.
public struct StepBounds: Equatable, Sendable {
    public var hr: BoundRange?
    public var kg: BoundRange?
    public var reps: BoundRange?
    public init(hr: BoundRange? = nil, kg: BoundRange? = nil, reps: BoundRange? = nil) {
        self.hr = hr
        self.kg = kg
        self.reps = reps
    }

    init(_ stored: Store.StepBounds) {
        func range(_ r: BoundsRange?) -> BoundRange? { r.map { BoundRange(low: $0.low, high: $0.high) } }
        self.init(hr: range(stored.hr), kg: range(stored.kg), reps: range(stored.reps))
    }

    var stored: Store.StepBounds {
        func range(_ r: BoundRange?) -> BoundsRange? { r.map { BoundsRange(low: $0.low, high: $0.high) } }
        return Store.StepBounds(hr: range(hr), kg: range(kg), reps: range(reps))
    }
}

/// What a step is, for its default range and how long its heart rate must stay outside one.
public enum StepKind: String, CaseIterable, Sendable {
    case warmup, easy, steady, tempo, intervalWork, recovery, strength, cooldown

    public var windowSec: Int {
        switch self {
        case .warmup, .easy: 90
        case .steady, .tempo, .strength: 60
        case .intervalWork: 20
        case .recovery: 30
        case .cooldown: 120
        }
    }

    public var low: Int? {
        switch self {
        case .warmup: 50
        case .easy: 57
        case .steady: 64
        case .tempo: 77
        case .intervalWork: 80
        case .recovery, .strength, .cooldown: nil
        }
    }

    public var high: Int? {
        switch self {
        case .warmup, .easy, .recovery: 70
        case .steady: 76
        case .tempo: 87
        case .intervalWork: 95
        case .strength: nil
        case .cooldown: 65
        }
    }
}

public enum StepPlace: String, Sendable { case warmup, main, cooldown }

public enum Bounds {
    public static let quietHighWorkSec = 60
    public static let defaultHrStopPct = 105
    public static let pregnantHrStopPct = 90
    public static let defaultRepsSlack = 2
    public static let defaultKgSlack = 0.1
    public static let maxBoundReps = 100
    /// How far past its planned end a recovery step's rest may run while the heart rate stays over its high end.
    public static let restExtensionSec = 60

    /// A number as JSON carries it: to 0.01.
    static func out(_ v: Double) -> Double { (v * 100).rounded() / 100 }

    private enum Band { case light, moderate, vigorous }

    private static func band(_ t: Target) -> Band? {
        let (moderate, vigorous): (Double, Double)
        switch t.type {
        case .hrPctMax: (moderate, vigorous) = (0.64, 0.77)
        case .rpe: (moderate, vigorous) = (12, 14)
        case .rir, .none: return nil
        }
        if t.low + 1e-9 >= vigorous { return .vigorous }
        if t.low + 1e-9 >= moderate { return .moderate }
        return .light
    }

    /// The kind of `block` at `place` in a session of `session`; `first` says it leads its group.
    public static func stepKind(session: SessionKind, place: StepPlace, block: Block, first: Bool = true) -> StepKind {
        if block.seconds == nil { return .strength }
        if place == .warmup { return .warmup }
        if place == .cooldown { return .cooldown }
        let b = band(block.target)
        if session == .intervals {
            switch b {
            case .vigorous: return .intervalWork
            case .moderate, .light: return .recovery
            case nil: return first ? .intervalWork : .recovery
            }
        }
        switch b {
        case .vigorous: return .tempo
        case .moderate: return .steady
        case .light, nil: return .easy
        }
    }

    /// The bounds of a step the coach gave none; nil when nothing bounds it.
    public static func defaultBounds(
        _ block: Block, _ kind: StepKind, cardio: Bool = true, pregnant: Bool = false, hrMeds: Bool = false
    ) -> StepBounds? {
        var hr: BoundRange?
        if !pregnant && !hrMeds && kind != .strength {
            if block.target.type == .hrPctMax {
                let low = (block.target.low * 100).rounded()
                let high = (block.target.high * 100).rounded()
                if low <= high { hr = BoundRange(low: low, high: high) }
            } else if cardio {
                hr = BoundRange(low: kind.low.map(Double.init), high: kind.high.map(Double.init))
            } else if kind == .warmup || kind == .cooldown {
                hr = BoundRange(high: kind.high.map(Double.init))
            }
        }
        var reps: BoundRange?
        var kg: BoundRange?
        if kind == .strength {
            let text = (block.reps ?? "").replacing(" each side", with: "", maxReplacements: 1)
            if let m = text.wholeMatch(of: /(\d{1,3})(?:[–-](\d{1,3}))?/), let low = Int(m.1) {
                let high = m.2.flatMap { Int($0) } ?? low
                reps = BoundRange(
                    low: Double(min(max(low - defaultRepsSlack, 0), maxBoundReps)),
                    high: Double(min(max(high + defaultRepsSlack, 0), maxBoundReps)))
            }
            if let planned = block.kg, planned > 0 {
                kg = BoundRange(low: out(planned * (1 - defaultKgSlack)), high: out(planned * (1 + defaultKgSlack)))
            }
        }
        if hr == nil && kg == nil && reps == nil { return nil }
        return StepBounds(hr: hr, kg: kg, reps: reps)
    }

    /// The stop ceiling in whole percent of the maximum: the coach's, else 90 in pregnancy, else none on a medicine
    /// that holds the heart rate down, else 105.
    public static func hrStopPct(_ coach: Int?, pregnant: Bool = false, hrMeds: Bool = false) -> Int? {
        if let coach { return coach }
        if pregnant { return pregnantHrStopPct }
        if hrMeds { return nil }
        return defaultHrStopPct
    }

    /// Dart's `(pct * hrMax / 100).round()`.
    public static func bpmOfPct(_ pct: Double, _ hrMax: Int) -> Int { Int((pct * Double(hrMax) / 100).rounded()) }

    public static func stopBpm(_ plan: SessionPlan, hrMax: Int, pregnant: Bool = false, hrMeds: Bool = false) -> Int? {
        hrStopPct(plan.hrStop, pregnant: pregnant, hrMeds: hrMeds).map { bpmOfPct(Double($0), hrMax) }
    }

    /// The bounds `block` is held to while the session runs: the coach's where it set any, else the defaults; heart
    /// rate in bpm, none without `hrMax`.
    public static func live(
        _ block: Block, _ kind: StepKind, coach: StepBounds? = nil, hrMax: Int?, cardio: Bool = true,
        pregnant: Bool = false, hrMeds: Bool = false
    ) -> LiveBounds {
        let b = coach ?? defaultBounds(block, kind, cardio: cardio, pregnant: pregnant, hrMeds: hrMeds)
        var hr: BoundRange?
        if let pct = b?.hr, let hrMax {
            hr = BoundRange(
                low: pct.low.map { Double(bpmOfPct($0, hrMax)) }, high: pct.high.map { Double(bpmOfPct($0, hrMax)) })
        }
        return LiveBounds(kind: kind, hr: hr, kg: b?.kg, reps: b?.reps)
    }
}

/// One step's bounds as a session holds it to them: heart rate in bpm, load in kilograms, reps as a count.
public struct LiveBounds: Equatable, Sendable {
    public var kind: StepKind
    public var hr: BoundRange?
    public var kg: BoundRange?
    public var reps: BoundRange?

    public init(kind: StepKind, hr: BoundRange? = nil, kg: BoundRange? = nil, reps: BoundRange? = nil) {
        self.kind = kind
        self.hr = hr
        self.kg = kg
        self.reps = reps
    }

    /// The heart part as the one judge takes it, the Watch's copy included.
    public func heart(ceiling: Int?) -> HeartBounds {
        HeartBounds(
            low: hr?.low.map { Int32($0) }, high: hr?.high.map { Int32($0) }, ceiling: ceiling.map { Int32($0) },
            window: Int32(kind.windowSec),
            quietHigh: kind == .intervalWork ? Int32(Bounds.quietHighWorkSec) : nil,
            restGate: kind == .recovery ? true : nil)
    }
}

public enum HeartRate {
    /// The highest rate a heart is taken to reach at an age: 208 less 0.7 a year (Tanaka 2001). Only the birth year is
    /// known, so the age is the one reached this year, which errs low by under a beat.
    public static func max(birthYear: Int, year: Int) -> Int { Int((208 - 0.7 * Double(Swift.max(0, year - birthYear))).rounded()) }
}
