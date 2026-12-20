import Foundation

/// A milk-ladder step lowered in a household while the household could not be reached. Lowering is the safe way,
/// so this phone acts on the lower step at once and keeps it, in a sealed device file, until the household's saved
/// step is at or below it; then the saved step is the one in force. A raise is never held.
public struct HeldLowering: Codable, Equatable, Sendable {
    public var hid: String
    public var childId: String
    /// 0: off the ladder.
    public var step: Int64

    public init(hid: String, childId: String, step: Int64) {
        self.hid = hid
        self.childId = childId
        self.step = step
    }
}

public struct HeldLowerings: Codable, Equatable, Sendable {
    public var held: [HeldLowering]

    public init(_ held: [HeldLowering] = []) { self.held = held }

    public var isEmpty: Bool { held.isEmpty }

    /// One per child: a second lowering of the same child keeps the lower of the two.
    public func holding(_ h: HeldLowering) -> HeldLowerings {
        var next = held.filter { $0.hid != h.hid || $0.childId != h.childId }
        let had = held.first { $0.hid == h.hid && $0.childId == h.childId }
        next.append(had.map { $0.step < h.step ? $0 : h } ?? h)
        return HeldLowerings(next)
    }

    public func step(for childId: String, in home: ShelfHome) -> Int64? {
        guard case .household(let hid, _) = home else { return nil }
        return held.first { $0.hid == hid && $0.childId == childId }?.step
    }

    /// `child` as this phone acts on it: the held step where it is lower than the saved one, the chart and confirm
    /// kept as a lowering keeps them. Never higher than saved.
    public func applied(to child: Dependent, id: String, in home: ShelfHome) -> Dependent {
        guard let step = step(for: id, in: home), let saved = child.ladder, step < saved.step else { return child }
        var out = child
        if step == 0 { out.ladder = nil } else { out.ladder?.step = step }
        return out
    }

    /// Without the lowerings the saved children already hold (the save landed, or the other phone lowered as far),
    /// and those of a child no longer on the shelf. Others in this home and every other home's are kept.
    public func settled(by saved: [(id: String, child: Dependent)], in home: ShelfHome) -> HeldLowerings {
        guard case .household(let hid, _) = home else { return self }
        return HeldLowerings(
            held.filter { h in
                guard h.hid == hid else { return true }
                guard let child = saved.first(where: { $0.id == h.childId })?.child else { return false }
                return (child.ladder?.step ?? 0) > h.step
            })
    }

    /// The lowerings still to save in `home`.
    public func owed(in home: ShelfHome) -> [HeldLowering] {
        guard case .household(let hid, _) = home else { return [] }
        return held.filter { $0.hid == hid }
    }
}
