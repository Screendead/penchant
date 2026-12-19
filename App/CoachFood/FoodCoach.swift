import CoachPhone
import Foundation

/// `talk`'s food variant on the phone: the food context it attaches, its tools, and its proposed meal and food
/// actions checked and run.
struct FoodCoach: AbilityHandling {
    func needs(_ ask: CoachAsk, context: PhoneTierContext) -> Set<CoachArea> { [.food] }
}
