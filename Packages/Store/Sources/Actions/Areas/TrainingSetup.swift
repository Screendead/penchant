import Foundation
import Store

extension ActionArea {
    /// `training.setProfile`, `training.setLoads`, `training.setStartWeek`, `coach.setRunsPlan`: `trainingProfiles/{uid}`.
    static var training: ActionArea { ActionArea() }
}
