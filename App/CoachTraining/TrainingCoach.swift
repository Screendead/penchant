import CoachPhone
import Foundation

/// `talk`'s training variant on the phone: the training context it attaches, breach turns, the weeks it writes,
/// and its proposed plan and session actions checked and run.
struct TrainingCoach: AbilityHandling {
    func needs(_ ask: CoachAsk, context: PhoneTierContext) -> Set<CoachArea> { [.training] }
}
