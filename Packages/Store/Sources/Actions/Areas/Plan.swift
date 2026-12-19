import Foundation
import Store

extension ActionArea {
    /// `training.setStartWeek`. Not yet here: `plan.setWeek`, `plan.setBlock`, `plan.recordRetest`, `session.move`,
    /// `session.skip`, `session.doToday`, `session.add`, `session.swapExercise`, `session.adjustDose`.
    static var plan: ActionArea { .startWeek }
}
