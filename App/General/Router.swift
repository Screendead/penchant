import CoachPhone
import Foundation

/// Every message goes to the coach that is given what they let it read, whatever words are in it. A trigger with no message
/// names its own ability.
@MainActor struct CoachRouter: CoachRouting {
    func plan(_ ask: CoachAsk, ability: Ability?, context: PhoneTierContext) -> RoutePlan {
        RoutePlan(ability: ability ?? Self.named(by: ask.trigger), needs: ask.trigger == .planDay ? [.food] : [])
    }

    static func named(by trigger: Trigger) -> Ability {
        switch trigger {
        case .note, .olderNotes: .notes
        case .tidyTags: .tags
        case .habitNames: .names
        case .escalate: .look
        case .weekReady: .week
        case .message, .retry, .notWhatIMeant, .planDay, .breach, .weekStart, .intakeDone, .afterSession, .weekReview, .checkInDue: .talk
        }
    }
}
