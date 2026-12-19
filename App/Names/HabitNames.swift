import CoachPhone
import Foundation

// Owner 9. Other names for a habit, filled by Claude in the background when a habit is made or renamed, while the
// coach is allowed. One small call per habit; only the habit's name and unit leave.

@MainActor struct HabitNames: AbilityHandling {
    /// Watches for a new or renamed habit and fills its other names. Sends nothing until the consent is given.
    static func attach(_ journal: JournalModel, _ coach: CoachCenter) {}
}
