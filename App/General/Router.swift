import CoachPhone
import Foundation

// Owner 4. The phone's side of routing: name the ability when the entry already knows it, so the server's router
// is skipped; say which areas a request cannot be answered without.

@MainActor struct CoachRouter: CoachRouting {
    func plan(_ ask: CoachAsk, ability: Ability?, context: PhoneTierContext) -> RoutePlan {
        if let ability { return RoutePlan(ability: ability) }
        // Logging with leftovers: the parser read part of it, so the words are entries.
        if let hint = ask.hint, !hint.read.isEmpty { return RoutePlan(ability: .log, needs: [.habits]) }
        return RoutePlan(ability: nil)
    }
}
