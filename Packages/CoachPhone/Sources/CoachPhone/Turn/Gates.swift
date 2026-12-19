import Foundation

/// The gates before anything is sent (`coach-brain.md` section 4), in the plan's order.
public enum Gate: Equatable, Sendable {
    case open
    case verify
    /// Never asked, or declined.
    case consent
    /// The request needs areas the consent does not tick.
    case area(Set<ConsentArea>)
    case offline
    case spent(returns: Date?)

    public static func check(
        verified: Bool, consent: ConsentRecord?, needs: Set<ConsentArea>, online: Bool, band: AllowanceBand
    ) -> Gate {
        guard verified else { return .verify }
        guard let consent else { return .consent }
        let missing = needs.subtracting(consent.areas)
        guard missing.isEmpty else { return .area(missing) }
        guard online else { return .offline }
        if band.level == .spent, band.returns.map({ $0 > Date() }) ?? true { return .spent(returns: band.returns) }
        return .open
    }
}

/// One line of what a reply read, in counts: "42 days of habit totals".
public struct ReadCount: Codable, Equatable, Sendable {
    public var area: ConsentArea
    public var words: String

    public init(_ area: ConsentArea, _ words: String) {
        self.area = area
        self.words = words
    }
}

/// The "what I read" line. Built by the client from what it sent, never by the model or an ability.
public struct ReadLine: Codable, Equatable, Sendable {
    /// In `ConsentArea.allCases` order.
    public var areas: [ConsentArea]
    /// Habit names went on the card and nothing else of Habits did.
    public var habitNames: Bool
    public var counts: [ReadCount]

    public init(areas: Set<ConsentArea> = [], habitNames: Bool = false, counts: [ReadCount] = []) {
        self.areas = ConsentArea.allCases.filter(areas.contains)
        self.habitNames = habitNames
        self.counts = counts
    }

    /// "Claude · read: habits, mood".
    public var words: String {
        var names = areas.map(\.rawValue)
        if areas.isEmpty {
            names = ["your question"] + (habitNames ? ["habit names"] : [])
        }
        return "Claude · read: " + names.joined(separator: ", ")
    }
}
