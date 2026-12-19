import Foundation
import Store

extension ActionArea {
    /// `meal.log`, `meal.fix`, `meal.delete`, `meal.countAs`: `meals` documents through `Writes.createRecord(.meals, …)`.
    static var meals: ActionArea { ActionArea() }
}
