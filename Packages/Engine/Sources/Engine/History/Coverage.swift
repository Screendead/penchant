import Foundation
import Store

/// How much of a range this phone can vouch for. A chart, a figure or a report draws only from `complete`.
public enum Coverage: Hashable, Sendable {
    case loading
    case complete
    /// The phone holds the range only from this day on.
    case partial(from: DayKey)

    /// What the store knows about one query shape.
    public struct Facts: Hashable, Sendable {
        /// A snapshot of the range's own query has arrived from the server.
        public var serverConfirmed: Bool
        /// The earliest day the cache is known to hold whole for this shape; nil when nothing says.
        public var syncedThrough: DayKey?
        /// The device has given up waiting for the server (offline, or past the read's patience).
        public var gaveUp: Bool

        public init(serverConfirmed: Bool, syncedThrough: DayKey?, gaveUp: Bool) {
            self.serverConfirmed = serverConfirmed
            self.syncedThrough = syncedThrough
            self.gaveUp = gaveUp
        }
    }

    /// Complete once the server confirmed the query or the synced-through mark reaches back to `start`; partial only
    /// after the device stopped waiting, from the mark (or from `today` when there is none); loading otherwise.
    public static func of(from start: DayKey, today: DayKey, _ facts: Facts) -> Coverage {
        if facts.serverConfirmed { return .complete }
        if let mark = facts.syncedThrough, mark <= start { return .complete }
        guard facts.gaveUp else { return .loading }
        return .partial(from: min(facts.syncedThrough ?? today, today))
    }

    public var isComplete: Bool { self == .complete }
}
