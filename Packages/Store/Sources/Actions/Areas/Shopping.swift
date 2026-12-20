import Foundation
import Store

extension ActionArea {
    /// `shopping.add`, `shopping.tick`, `shopping.untick`, `shopping.remove` and `spend.log`: ticks are a field-only update of the plan's `ticks`, never a plan rewrite.
    static var shopping: ActionArea { ActionArea() }
}
