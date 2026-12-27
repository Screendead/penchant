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
    /// Its amount against the habit's usual entry: 1 is a usual one, 2 a double.
    public let size: Double
    /// What VoiceOver reads for this bead alone: "Coffee, 1 cup, 07:12". Without one the dial reads as one summary.
    public let label: String?

    public init(id: String, minute: Int, slot: Int, pending: Bool = false, size: Double = 1, label: String? = nil) {
        self.size = size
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
    /// A usual entry's bead's radius in dial units: two of them just clear each other on neighbouring tracks, 16 apart.
    public static let beadRadius: CGFloat = 7.25
    /// A bead's area grows with its amount.
    public static func radius(_ bead: DialBead) -> CGFloat { min(max(beadRadius * sqrt(max(bead.size, 0)), 5), 14) }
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

    /// On a day of more entries than this, the entries of each hour that holds several join into one arc.
    public static let mergeAbove = 48

    /// The hours drawn as one arc, each with its beads in time order.
    public static func busyHours(_ beads: [DialBead]) -> [(hour: Int, beads: [DialBead])] {
        guard beads.count > mergeAbove else { return [] }
        return Dictionary(grouping: beads) { min(max($0.minute, 0), 1439) / 60 }.filter { $0.value.count > 1 }
            .map { ($0.key, $0.value.sorted { ($0.minute, $0.id) < ($1.minute, $1.id) }) }.sorted { $0.0 < $1.0 }
    }

    /// The minutes an hour's arc runs between, inset so its round ends clear its neighbours'.
    public static func arc(hour: Int) -> (from: Double, to: Double) {
        let inset = Double((beadRadius + beadGap / 2) / DialGeometry.beadTrack) / (2 * .pi) * 1440
        return (Double(hour * 60) + inset, Double((hour + 1) * 60) - inset)
    }

    /// Each bead sits at its minute's angle on the first of `DialGeometry.stackTracks` where it clears every bead
    /// placed before it (earlier minutes first), so a crowd steps out, then in. When no track is clear it moves
    /// along to the nearest minute where one is, an hour at most. Positions come back in the order given.
    public static func positions(_ beads: [DialBead]) -> [BeadPosition] {
        let tracks = DialGeometry.stackTracks
        let ordered = beads.sorted { ($0.minute, $0.id) < ($1.minute, $1.id) }
        var placed: [String: BeadPosition] = [:]
        var all: [(at: CGPoint, radius: CGFloat)] = []

        for bead in ordered {
            let minute = Double(min(max(bead.minute, 0), 1439)), own = radius(bead)
            var best: (track: Int, room: CGFloat, center: CGPoint)?
            func clear(_ minute: Double) -> Bool {
                for (index, radius) in tracks.enumerated() {
                    let center = point(minute: minute, radius: radius)
                    let room = all.map { hypot($0.at.x - center.x, $0.at.y - center.y) - $0.radius }.min() ?? .infinity
                    if best == nil || room > best!.room { best = (index, room, center) }
                    if room >= own + beadGap - 0.01 {
                        best = (index, room, center)
                        return true
                    }
                }
                return false
            }
            // Every track taken at its minute: the nearest place either side that clears.
            if !clear(minute) {
                for aside in stride(from: 2.0, through: 60, by: 2) where clear(minute - aside) || clear(minute + aside) { break }
            }
            guard let best else { continue }
            all.append((best.center, own))
            placed[bead.id] = BeadPosition(id: bead.id, center: best.center, track: best.track)
        }
        return beads.compactMap { placed[$0.id] }
    }
}

/// A feeling as the dial draws it: a petal in its family's colour, longer the stronger it was. No colour is "can't say".
public struct RimPetal: Hashable, Sendable {
    public let fill: RGBA?
    public let strength: Int?

    public init(fill: RGBA?, strength: Int?) {
        self.fill = fill
        self.strength = strength
    }

    static let base: CGFloat = 130
    static let halfWidth: CGFloat = 5
    /// Where a tap or a screen reader finds the mood.
    static let centre: CGFloat = base + 8
    private static let gap: CGFloat = 1.2
    private static let lengths: [CGFloat] = [9, 11, 13, 15, 17]
    /// Beside a numeral no petal reaches past this, so the numeral stays whole.
    private static let besideNumeral: CGFloat = 140

    /// How far out it reaches at `angle`, a turn in radians.
    func length(at angle: Double) -> CGFloat {
        let long = strength.flatMap { Self.lengths.indices.contains($0 - 1) ? Self.lengths[$0 - 1] : nil } ?? 13
        for hour in stride(from: 0, to: 24, by: 6) {
            let d = abs(angle - DialLayout.angle(minute: Double(hour * 60))).truncatingRemainder(dividingBy: 2 * .pi)
            if min(d, 2 * .pi - d) < 0.2 { return min(long, Self.besideNumeral - Self.base) }
        }
        return long
    }

    /// The turn between two petals side by side, their bases touching.
    static let step = Double((2 * halfWidth + gap) / base)

    /// Each mood's angle: its minute's, or as near as leaves every petal whole, neighbours moved apart evenly.
    static func angles(_ marks: [RimMark]) -> [String: Double] {
        var groups: [(marks: [(id: String, petals: Int)], middle: Double, count: Int)] = []
        for mark in marks.filter(\.mood).sorted(by: { ($0.minute, $0.id) < ($1.minute, $1.id) }) {
            groups.append(([(mark.id, mark.petals?.count ?? 1)], DialLayout.angle(minute: Double(mark.minute)), mark.petals?.count ?? 1))
            while groups.count > 1 {
                let b = groups[groups.count - 1], a = groups[groups.count - 2]
                guard b.middle - a.middle < Double(a.count + b.count) / 2 * step else { break }
                let count = a.count + b.count
                groups.removeLast(2)
                groups.append((a.marks + b.marks, (a.middle * Double(a.count) + b.middle * Double(b.count)) / Double(count), count))
            }
        }
        var out: [String: Double] = [:]
        for group in groups {
            var from = group.middle - Double(group.count) / 2 * step
            for mark in group.marks {
                out[mark.id] = from + Double(mark.petals) / 2 * step
                from += Double(mark.petals) * step
            }
        }
        return out
    }
}

/// A meal or a session on the dial's rim, drawn in ink, or a mood outside it in its feelings' own colours.
public struct RimMark: Identifiable, Hashable, Sendable {
    public let id: String
    /// Minutes after local midnight, 0 to 1439.
    public let minute: Int
    /// A session's length; nil draws a meal's dot.
    public let minutes: Int?
    /// A session's arc is hollow until it is done.
    public let done: Bool
    public let label: String?
    /// A mood's feelings; nil for a meal or a session.
    public let petals: [RimPetal]?

    public var mood: Bool { petals != nil }

    public init(moodID id: String, minute: Int, petals: [RimPetal], label: String? = nil) {
        self.id = id
        self.minute = minute
        minutes = nil
        done = true
        self.label = label
        self.petals = petals
    }

    public init(id: String, minute: Int, minutes: Int? = nil, done: Bool = true, label: String? = nil) {
        petals = nil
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
    /// The middle of the mark, for a finger or a screen reader.
    func centre(_ angles: [String: Double]) -> CGPoint {
        if let a = angles[id] { return CGPoint(x: RimPetal.centre * cos(a), y: RimPetal.centre * sin(a)) }
        return DialLayout.point(minute: arc.map { ($0.from + $0.to) / 2 } ?? Double(minute), radius: DialGeometry.rim)
    }
}
