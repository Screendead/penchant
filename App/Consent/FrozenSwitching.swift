import CoachPhone
import Store

/// The frozen app's coach switches (coach-brain.md section 9). `App/Live` turns them off in Firestore; previews and
/// renders have none, or a fake.
protocol FrozenSwitching: Sendable {
    /// Throws when nothing was written, so the frozen app keeps those switches on.
    func turnOff(_ off: FrozenShares) async throws
}

extension FrozenShares {
    /// The frozen switches behind these areas. Notes, food and training have none.
    init(_ areas: Set<CoachArea>) {
        self = []
        if areas.contains(.habits) { insert(.habits) }
        if areas.contains(.findings) { insert(.findings) }
        if areas.contains(.mood) { insert(.mood) }
        if areas.contains(.calendar) { insert(.calendar) }
        if areas.contains(.health) { insert(.health) }
    }

    static let all: FrozenShares = [.habits, .findings, .mood, .calendar, .health]
}

/// Renders only: every switch-off is refused, as for a coachState sealed under a key this phone lacks.
struct RefusingFrozenSwitches: FrozenSwitching {
    func turnOff(_ off: FrozenShares) async throws { throw FrozenSwitchesRefusal.locked }
}
