import CoachPhone
import Foundation

/// `talk`'s food variant on the phone: the food parts it attaches (`meals`, `kitchen`, `household`), the tool calls
/// it answers, and its proposed meal and food actions checked and run. A tool call it does not know is refused
/// `unknown_tool`, which hands it to the next handler.
struct FoodCoach: AbilityHandling {
    /// The action ids this handler applies; a reply holding one comes here whole.
    static func applies(_ action: String) -> Bool { action.hasPrefix("meal.") || action.hasPrefix("food.") }
}
