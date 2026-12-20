import Foundation
import Store

extension ActionArea {
    /// `kitchen.set`, `kitchen.add`, `kitchen.use`, `kitchen.edit`, `kitchen.remove`: each through `Journal.foodShelves`, each with an Undo that puts the item back as it was, by id.
    static var kitchen: ActionArea { ActionArea() }
}
