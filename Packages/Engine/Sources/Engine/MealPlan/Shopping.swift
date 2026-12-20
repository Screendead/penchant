import Foundation
import Store

/// How a recipe's ingredient is bought: tsp and tbsp are both a spoonful, which is never to buy.
public enum ShopMeasure: String, Sendable { case g, ml, item, spoon }

public struct ShoppingLine: Equatable, Sendable, Identifiable {
    /// `shopLineKey` on master, `sameName|measure`: the key a tick is stored under. A hand-added line's id is its
    /// `ShoppingExtra.id`.
    public var id: String
    public var name: String
    public var measure: ShopMeasure?
    public var need: Double?
    public var have: Double
    /// What the kitchen holds in another unit, in words; such a line is to check, not to buy.
    public var held: String?
    public var price: Double?
    public var ticked: Bool
    /// Added by hand, not from the plan.
    public var byHand: Bool
    /// The kitchen item this line was matched to, once the person confirmed or corrected the match.
    public var kitchenItemID: String?
}

/// The shopping list: what the plan's cooked meals from today to Sunday need, less what the kitchen holds, then the
/// lines added by hand. Derived, never stored; only ticks and hand-added lines are.
public struct ShoppingList: Equatable, Sendable {
    public var buy: [ShoppingLine] = []
    /// Spoonfuls with nothing held, and names held only in another unit.
    public var check: [ShoppingLine] = []

    /// `shoppingList` on master, with `extras` appended to `buy` and `ticks` applied. A need is covered when the
    /// same-unit amounts held reach it exactly (no epsilon). A meal a child on the milk ladder may not have is not on
    /// the plan by the time this runs, so its lines are already gone.
    public static func of(plan: MealPlan?, ticks: ShoppingTicks?, kitchen: [KitchenEntry], extras: ShoppingExtras?, today: DayKey)
        -> ShoppingList
    {
        ShoppingList()
    }

    /// "Shopping for meals from 14 Dec" and the lines still to buy.
    public func shareText(from weekStart: DayKey, locale: Locale) -> String { "" }
}

/// A receipt's total, read on the phone from recognised lines (`receipt_reading.dart` on master).
public struct ReceiptReading: Equatable, Sendable {
    public var choices: [Double] = []
    /// Set only when the lines agree on one total.
    public var proposed: Double?

    public static func read(_ lines: [String]) -> ReceiptReading { ReceiptReading() }
}
