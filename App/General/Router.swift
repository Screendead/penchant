import CoachPhone
import Foundation

// Owner 4. The phone's side of routing (`coach-brain.md` 5.1): name the ability when the entry already knows it, so
// the server's router is skipped; say which areas a request cannot be answered without. Anything else goes to the
// server's router, which reads only the words, the recent turns' first lines and the switches; the parts go to the
// specialist it picks.

@MainActor struct CoachRouter: CoachRouting {
    func plan(_ ask: CoachAsk, ability: Ability?, context: PhoneTierContext) -> RoutePlan {
        if let ability = ability ?? Self.named(by: ask.trigger) {
            return RoutePlan(ability: ability, needs: ability == .log ? [.habits] : ask.trigger == .planDay ? [.food] : [])
        }
        // Logging with leftovers: the parser read part of it, so the words are entries.
        if let hint = ask.hint, !hint.read.isEmpty { return RoutePlan(ability: .log, needs: [.habits]) }
        return RoutePlan(ability: nil)
    }

    /// A background trigger always names its ability.
    static func named(by trigger: Trigger) -> Ability? {
        switch trigger {
        case .note, .olderNotes: .notes
        case .tidyTags: .tags
        case .habitNames: .names
        case .planDay, .breach, .weekStart, .intakeDone: .talk
        case .escalate: .look
        case .weekReady: .week
        case .message, .retry, .notWhatIMeant: nil
        }
    }
}
