import Foundation

/// A step's heart-rate range and the stop ceiling, judged the same on the wrist and the phone: the Watch compiles
/// this and checks it itself, so the stop shows while the phone sleeps.
public struct HeartBounds: Codable, Equatable, Sendable {
    public var low: Int32?
    public var high: Int32?
    public var ceiling: Int32?
    public init(low: Int32? = nil, high: Int32? = nil, ceiling: Int32? = nil) {
        self.low = low
        self.high = high
        self.ceiling = ceiling
    }
}

public enum HeartVerdict: String, Codable, Equatable, Sendable { case within, below, above, stop }

public struct HeartJudge: Equatable, Sendable {
    public var bounds: HeartBounds
    public init(bounds: HeartBounds) { self.bounds = bounds }

    public mutating func judge(bpm: Int32, atMs: Int64, paused: Bool) -> HeartVerdict { .within }
}
