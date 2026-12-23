import CoreGraphics
import Foundation

/// One entry on the dial.
public struct DialBead: Identifiable, Hashable, Sendable {
    public let id: String
    /// Minutes after local midnight, 0 to 1439.
    public let minute: Int
    /// The habit's place in creation order.
    public let slot: Int
    /// Written on this phone, not yet on the server.
    public let pending: Bool
    /// What VoiceOver reads for this bead alone: "Coffee, 1 cup, 07:12". Without one the dial reads as one summary.
    public let label: String?

    public init(id: String, minute: Int, slot: Int, pending: Bool = false, label: String? = nil) {
        self.id = id
        self.minute = minute
        self.slot = slot
        self.pending = pending
        self.label = label
    }
}

/// Where a bead sits, in `DialGeometry` units from the dial's centre, y down.
public struct BeadPosition: Identifiable, Hashable, Sendable {
    public let id: String
    public let center: CGPoint
    /// Index into `DialGeometry.stackTracks`.
    public let track: Int

    public init(id: String, center: CGPoint, track: Int) {
        self.id = id
        self.center = center
        self.track = track
    }
}

public enum DialLayout {
    /// A bead's radius in dial units.
    public static let beadRadius: CGFloat = 6
    /// The least space between two beads' edges.
    public static let beadGap: CGFloat = 1.5

    /// Radians clockwise from 00 at the top, in screen coordinates (y down).
    public static func angle(minute: Double) -> Double {
        minute / 1440 * 2 * .pi - .pi / 2
    }

    public static func point(minute: Double, radius: CGFloat) -> CGPoint {
        let a = angle(minute: minute)
        return CGPoint(x: radius * cos(a), y: radius * sin(a))
    }

    /// Each bead sits at its minute's angle on the first of `DialGeometry.stackTracks` where it clears every bead
    /// placed before it (earlier minutes first), so a crowd steps out, then in. When no track is clear it takes the
    /// one with the most room. Positions come back in the order given.
    public static func positions(_ beads: [DialBead]) -> [BeadPosition] {
        let tracks = DialGeometry.stackTracks
        let clearance = 2 * beadRadius + beadGap
        let ordered = beads.sorted { ($0.minute, $0.id) < ($1.minute, $1.id) }
        var placed: [String: BeadPosition] = [:]
        var all: [CGPoint] = []

        for bead in ordered {
            let minute = Double(min(max(bead.minute, 0), 1439))
            var best: (track: Int, room: CGFloat, center: CGPoint)?
            for (index, radius) in tracks.enumerated() {
                let center = point(minute: minute, radius: radius)
                let room = all.map { hypot($0.x - center.x, $0.y - center.y) }.min() ?? .infinity
                if room >= clearance {
                    best = (index, room, center)
                    break
                }
                if best == nil || room > best!.room { best = (index, room, center) }
            }
            guard let best else { continue }
            all.append(best.center)
            placed[bead.id] = BeadPosition(id: bead.id, center: best.center, track: best.track)
        }
        return beads.compactMap { placed[$0.id] }
    }
}

/// A meal, a mood or a session on the dial's rim, drawn in ink: colour means habits only.
public struct RimMark: Identifiable, Hashable, Sendable {
    public let id: String
    /// Minutes after local midnight, 0 to 1439.
    public let minute: Int
    /// A session's length; nil draws a meal's dot.
    public let minutes: Int?
    /// A session's arc is hollow until it is done.
    public let done: Bool
    public let label: String?
    /// A mood's ring, where a meal is a dot.
    public let mood: Bool

    public init(moodID id: String, minute: Int, label: String? = nil) {
        self.id = id
        self.minute = minute
        minutes = nil
        done = true
        self.label = label
        mood = true
    }

    public init(id: String, minute: Int, minutes: Int? = nil, done: Bool = true, label: String? = nil) {
        mood = false
        self.id = id
        self.minute = minute
        self.minutes = minutes
        self.done = done
        self.label = label
    }

    /// A session's arc is drawn at least 12 minutes long and stops at midnight.
    public var arc: (from: Double, to: Double)? {
        guard let minutes else { return nil }
        let from = Double(min(max(minute, 0), 1439))
        return (from, min(from + Double(max(minutes, 12)), 1440))
    }

    public static let dotRadius: CGFloat = 3.5
    public static let arcWidth: CGFloat = 5
}
