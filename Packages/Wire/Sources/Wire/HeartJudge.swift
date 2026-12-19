import Foundation

/// A step's heart-rate range and the stop ceiling, judged the same on the wrist and the phone: the Watch compiles
/// this and checks it itself, so the stop shows while the phone sleeps.
public struct HeartBounds: Codable, Equatable, Sendable {
    public var low: Int32?
    public var high: Int32?
    public var ceiling: Int32?
    /// Seconds every reading must stay outside the range to break it: the step kind's window.
    public var window: Int32?
    /// Seconds into the step before the high end is judged, where it waits longer than `HeartJudge.quietMs`.
    public var quietHigh: Int32?
    /// A recovery step: over its high end is no breach; it holds the rest on instead (`restHeld`).
    public var restGate: Bool?

    public init(
        low: Int32? = nil, high: Int32? = nil, ceiling: Int32? = nil, window: Int32? = nil,
        quietHigh: Int32? = nil, restGate: Bool? = nil
    ) {
        self.low = low
        self.high = high
        self.ceiling = ceiling
        self.window = window
        self.quietHigh = quietHigh
        self.restGate = restGate
    }

    var hasRange: Bool { low != nil || high != nil }
}

public enum HeartVerdict: String, Codable, Equatable, Sendable { case within, below, above, stop }

/// A breach one reading made: the stop ceiling, or the range left on one side for the whole window.
public struct HeartFire: Equatable, Sendable {
    public var verdict: HeartVerdict
    /// The stretch's mean, rounded half away from zero.
    public var mean: Int32
    public var outsideMs: Int64
}

struct HeartStretch: Codable, Equatable, Sendable {
    var fromMs: Int64?
    var lastMs: Int64?
    var n: Int32 = 0
    var sum: Int64 = 0

    mutating func reset() { self = HeartStretch() }

    mutating func add(_ bpm: Int32, _ atMs: Int64) {
        if let lastMs, atMs - lastMs > HeartJudge.sustainedGapMs { reset() }
        if fromMs == nil { fromMs = atMs }
        lastMs = atMs
        n += 1
        sum += Int64(bpm)
    }

    var lengthMs: Int64 {
        guard let fromMs, let lastMs else { return 0 }
        return lastMs - fromMs
    }

    var mean: Int32 { n == 0 ? 0 : Int32((Double(sum) / Double(n)).rounded()) }
}

/// The one heart-rate judge, on the Watch and in the phone's session engine. Times are epoch milliseconds of when a
/// reading was taken, never when it arrived: readings reach the phone in bursts after the link drops.
public struct HeartJudge: Codable, Equatable, Sendable {
    public static let stopWindowMs: Int64 = 20_000
    public static let sustainedReadings: Int32 = 3
    public static let sustainedGapMs: Int64 = 20_000
    public static let stopSettleBpm: Int32 = 10
    public static let sensorJumpBpm: Int32 = 30
    public static let sensorJumpWithinMs: Int64 = 5_000
    public static let quietMs: Int64 = 30_000
    public static let defaultWindowSec: Int32 = 60

    public var bounds: HeartBounds {
        didSet {
            if bounds.ceiling != oldValue.ceiling { over.reset() }
        }
    }

    var gateAtMs: Int64?
    var gateBpm: Int32?
    var workFromMs: Int64?
    public private(set) var pausedAtMs: Int64?
    public private(set) var side: Int32 = 0
    var out = HeartStretch()
    public private(set) var armed = true
    var rearmedAtMs: Int64?
    var over = HeartStretch()
    public private(set) var lastBpm: Int32?

    public init(bounds: HeartBounds) { self.bounds = bounds }

    public var paused: Bool { pausedAtMs != nil }
    public var outsideMs: Int64 { out.lengthMs }

    /// A step begins; with `leadIn` its work has not, and `began` says when it does.
    public mutating func enter(_ bounds: HeartBounds, atMs: Int64, leadIn: Bool = false) {
        self.bounds = bounds
        workFromMs = leadIn ? nil : atMs
        resetRange()
    }

    public mutating func began(atMs: Int64) {
        guard workFromMs == nil else { return }
        workFromMs = atMs
        resetRange()
    }

    /// The step's range changed under it: its quiet seconds are not started over.
    public mutating func moveRange(_ bounds: HeartBounds) {
        self.bounds = bounds
        resetRange()
    }

    public mutating func pause(atMs: Int64) {
        if pausedAtMs == nil { pausedAtMs = atMs }
    }

    /// The time paused is not part of the step, and a sustained stretch starts again.
    public mutating func resume(atMs: Int64) {
        guard let at = pausedAtMs else { return }
        pausedAtMs = nil
        if let from = workFromMs { workFromMs = from + (atMs - max(from, at)) }
        resetRange()
        over.reset()
    }

    mutating func takes(_ bpm: Int32, _ atMs: Int64) -> Bool {
        if let last = gateAtMs, let lastBpm = gateBpm {
            if atMs <= last { return false }
            if atMs - last <= Self.sensorJumpWithinMs && abs(bpm - lastBpm) > Self.sensorJumpBpm { return false }
        }
        gateAtMs = atMs
        gateBpm = bpm
        return true
    }

    /// The breach this reading makes, if any. A range breach repeats on each reading while it holds: the caller
    /// keeps which step and side already broke.
    public mutating func read(bpm: Int32, atMs: Int64) -> HeartFire? {
        guard takes(bpm, atMs) else { return nil }
        lastBpm = bpm
        return stop(bpm, atMs) ?? range(bpm, atMs)
    }

    /// As `read`, for a face that keeps no pause of its own.
    public mutating func judge(bpm: Int32, atMs: Int64, paused: Bool) -> HeartVerdict {
        if paused { pause(atMs: atMs) } else { resume(atMs: atMs) }
        return read(bpm: bpm, atMs: atMs)?.verdict ?? .within
    }

    /// The other face's stop check fired (the Watch's, with the phone asleep): whichever says it first counts, and
    /// a report from before this check re-armed was already answered.
    public mutating func otherStop(atMs: Int64?) -> Bool {
        guard !paused, armed else { return false }
        if let atMs, let rearmedAtMs, atMs <= rearmedAtMs { return false }
        armed = false
        over.reset()
        return true
    }

    /// On a recovery step, whether the last reading holds the rest on past its planned end.
    public var restHeld: Bool {
        guard bounds.restGate == true, let high = bounds.high, let lastBpm else { return false }
        return lastBpm > high
    }

    mutating func resetRange() {
        side = 0
        out.reset()
    }

    mutating func stop(_ bpm: Int32, _ atMs: Int64) -> HeartFire? {
        guard let ceiling = bounds.ceiling, ceiling > 0 else { return nil }
        if bpm < ceiling {
            over.reset()
            if !armed && bpm <= ceiling - Self.stopSettleBpm {
                armed = true
                rearmedAtMs = atMs
            }
            return nil
        }
        if paused {
            over.reset()
            return nil
        }
        over.add(bpm, atMs)
        guard armed, over.n >= Self.sustainedReadings, over.lengthMs >= Self.stopWindowMs else { return nil }
        armed = false
        return HeartFire(verdict: .stop, mean: over.mean, outsideMs: over.lengthMs)
    }

    mutating func range(_ bpm: Int32, _ atMs: Int64) -> HeartFire? {
        guard !paused, bounds.hasRange, let from = workFromMs else {
            resetRange()
            return nil
        }
        var now: Int32 = 0
        if let high = bounds.high, bpm > high {
            now = bounds.restGate == true ? 0 : 1
        } else if let low = bounds.low, bpm < low {
            now = -1
        }
        let quiet = now > 0 ? bounds.quietHigh.map { Int64($0) * 1000 } ?? Self.quietMs : Self.quietMs
        if now == 0 || atMs < from + quiet {
            resetRange()
            return nil
        }
        if now != side { resetRange() }
        side = now
        out.add(bpm, atMs)
        let window = Int64(bounds.window ?? Self.defaultWindowSec) * 1000
        guard out.n >= Self.sustainedReadings, out.lengthMs >= window else { return nil }
        return HeartFire(verdict: now > 0 ? .above : .below, mean: out.mean, outsideMs: out.lengthMs)
    }
}
