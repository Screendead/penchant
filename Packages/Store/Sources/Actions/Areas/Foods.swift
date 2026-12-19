import Foundation
import Store

extension ActionArea {
    /// `food.save`, `food.edit`, `food.delete`: saved foods inside `coachState`, through `Journal.applyCoachState`.
    static var foods: ActionArea { ActionArea() }
}
