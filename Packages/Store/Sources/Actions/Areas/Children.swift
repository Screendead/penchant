import Foundation
import Store

extension ActionArea {
    /// `child.draft`: non-clinical fields only. Allergies, the ladder step, the dairy cut and who set them have no action.
    static var children: ActionArea { ActionArea() }
}
