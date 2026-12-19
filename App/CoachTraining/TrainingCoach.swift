import CoachPhone
import Foundation

/// `talk`'s train variant on the phone: the training parts it attaches (`sessions`, `logs`, `plan`, `intake`,
/// `workouts`), breach turns, the weeks it writes, and its proposed plan and session actions checked and run. A
/// tool call it does not know is refused `unknown_tool`, which hands it to the next handler.
struct TrainingCoach: AbilityHandling {
    /// The action ids this handler applies; a reply holding one comes here whole.
    static func applies(_ action: String) -> Bool {
        ["training.", "plan.", "session.", "intake.", "owed.", "coach."].contains { action.hasPrefix($0) }
    }
}
