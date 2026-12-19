import CoreGraphics

/// One entry on the dial.
public struct DialBead: Identifiable, Hashable, Sendable {
    public let id: String
    /// Minutes after local midnight, 0 to 1439.
    public let minute: Int
    /// The habit's place in creation order.
    public let slot: Int
    /// Written on this phone, not yet on the server.
    public let pending: Bool

    public init(id: String, minute: Int, slot: Int, pending: Bool = false) {
        self.id = id
        self.minute = minute
        self.slot = slot
        self.pending = pending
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
    public static func positions(_ beads: [DialBead]) -> [BeadPosition] { [] }
}
