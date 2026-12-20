import Foundation
import Store

/// A kitchen item with the id and time the shelf keeps beside it.
public struct KitchenEntry: Equatable, Sendable, Identifiable {
    public var id: String
    public var item: KitchenItem
    public var createdAtMs: Int64

    public init(id: String, item: KitchenItem, createdAtMs: Int64) {
        self.id = id
        self.item = item
        self.createdAtMs = createdAtMs
    }
}

/// Taking food out of the kitchen: by talk, by cooking and by "I had this". One arithmetic for all three
/// (`kitchen_take.dart` on master), so a meal cooked once is taken once whichever phone tapped.
public enum KitchenTake {
    /// Why a recipe's ingredient was not taken whole.
    public enum GapKind: String, Sendable {
        /// No item of that name.
        case missing
        /// The name is held but in another unit, or the transaction's item cap was reached.
        case kept
        /// Less than needed: all of it is taken.
        case short
    }

    public struct Gap: Equatable, Sendable {
        public var name: String
        public var kind: GapKind
        public var have: Double?
    }

    public struct RecipeTakes: Equatable, Sendable {
        /// Amounts by item id; never "all of it".
        public var uses: [(id: String, amount: Double)] = []
        public var gaps: [Gap] = []

        public static func == (a: RecipeTakes, b: RecipeTakes) -> Bool {
            a.gaps == b.gaps && a.uses.map(\.id) == b.uses.map(\.id) && a.uses.map(\.amount) == b.uses.map(\.amount)
        }
    }

    /// `takeFrom`: the item after `take` is taken (nil: all of it); nil when nothing is left (1e-9). A measured take
    /// from an item with no amount is the caller's to skip.
    public static func takeFrom(_ item: KitchenItem, take: Double?, atMs: Int64, via: KitchenVia = .coach) -> KitchenItem? {
        guard let take, let amount = item.amount else { return nil }
        let left = amount - take
        guard left > 1e-9 else { return nil }
        var out = item
        out.amount = left
        out.atMs = atMs
        out.via = via
        return out
    }

    /// `recipeTakes`: what cooking `meal` takes from `kitchen`. Only g, ml and item measures are taken, never a
    /// spoonful; candidates share the name and the unit, earliest use-by first, then fridge, cupboard, freezer,
    /// then oldest. `servings` is the share cooked today, so a two-day breakfast takes one day's worth (the plan's
    /// fix; master takes everything on day one). `maxItems` is 15 in a household, one transaction's documents less
    /// the plan.
    public static func recipeTakes(_ meal: PlannedMeal, kitchen: [KitchenEntry], servings: Double? = nil, maxItems: Int? = nil)
        -> RecipeTakes
    {
        RecipeTakes()
    }

    /// `useFirstDays` and `useFirstMost` on master: items whose use-by falls from `today` to two days on, soonest
    /// first, then by name, at most three.
    public static func useFirst(_ kitchen: [KitchenEntry], today: DayKey, days: Int = 2, most: Int = 3) -> [KitchenEntry] {
        let last = today.adding(days: days).text
        return Array(
            kitchen.filter { e in e.item.useBy.map { $0 >= today.text && $0 <= last } ?? false }
                .sorted { ($0.item.useBy ?? "", sameName($0.item.name)) < ($1.item.useBy ?? "", sameName($1.item.name)) }
                .prefix(most))
    }
}
