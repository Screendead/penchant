import Foundation
import Store

extension ActionArea {
    /// `mealPlan.set`, `mealPlan.editMeal`, `mealPlan.had`, `mealPlan.setCook`: a plan is written in the frozen app's shape; Undo restores the week as it was.
    static var mealPlans: ActionArea { ActionArea() }
}
