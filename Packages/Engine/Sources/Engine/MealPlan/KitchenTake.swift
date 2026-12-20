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
/// (`kitchen_take.dart` on master, vector 37), so a meal cooked once is taken once whichever phone tapped.
public enum KitchenTake {
    /// Why a recipe's ingredient was not taken whole.
    public enum GapKind: String, Sendable {
        /// No item of that name.
        case missing
        /// The name is held but with no amount or in another unit, or the transaction's item cap was reached.
        case kept
        /// Less than needed: all of it is taken.
        case short
    }

    public struct Gap: Equatable, Sendable {
        /// As the recipe names it.
        public var name: String
        public var kind: GapKind
        public var measure: ShopMeasure
        public var need: Double
        /// What there was to take, for a short one; 0 otherwise.
        public var have: Double
    }

    public struct RecipeTakes: Equatable, Sendable {
        /// Amounts by item id, in the order taken; never "all of it".
        public var uses: [(id: String, amount: Double)] = []
        public var gaps: [Gap] = []

        public static func == (a: RecipeTakes, b: RecipeTakes) -> Bool {
            a.gaps == b.gaps && a.uses.map(\.id) == b.uses.map(\.id) && a.uses.map(\.amount) == b.uses.map(\.amount)
        }
    }

    /// The item after `take` is taken (nil: all of it); nil when nothing is left (1e-9). A measured take from an item
    /// with no amount is the caller's to refuse or skip.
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

    /// What one take did to one item, so it can be put back.
    public struct Took: Equatable, Sendable {
        public var id: String
        /// The item as it was read before the take.
        public var before: KitchenItem
        public var createdAtMs: Int64
        /// What was taken, in `before`'s unit.
        public var amount: Double

        public init(id: String, before: KitchenItem, createdAtMs: Int64, amount: Double) {
            self.id = id
            self.before = before
            self.createdAtMs = createdAtMs
            self.amount = amount
        }
    }

    /// `now` with `took` put back, as of `atMs`: the item as it was before when nothing has changed it since, the
    /// take's amount added when something has, and when it is gone, made again holding what was taken. Nil when
    /// `now` holds it in another unit or with no amount, which leaves it as it is.
    public static func putBack(_ now: KitchenItem?, _ took: Took, atMs: Int64) -> KitchenItem? {
        let before = took.before
        guard let now else {
            var made = before
            made.amount = took.amount
            return made
        }
        guard let had = now.amount, now.unit == before.unit else { return nil }
        let amount = had + took.amount
        if abs(amount - (before.amount ?? 0)) <= 1e-9 && now.name == before.name && now.place == before.place {
            return before
        }
        var out = now
        out.amount = amount
        out.atMs = atMs
        out.via = .person
        return out
    }

    /// One line of what cooked meals need: same name and measure added up, the first spelling kept, in the order
    /// first met (`recipeNeeds` on master, whose map keeps insertion order).
    public struct Need: Equatable, Sendable {
        public var key: String
        public var measure: ShopMeasure
        public var name: String
        public var need: Double
    }

    /// `recipeNeeds`: tbsp counted as three tsp, both a spoonful; a leftover needs nothing.
    public static func needs(_ meals: [PlannedMeal], scale: (PlannedMeal) -> Double = { _ in 1 }) -> [Need] {
        var out: [Need] = []
        var at: [String: Int] = [:]
        for meal in meals where meal.leftover == nil {
            let k = scale(meal)
            for i in meal.ingredients {
                let measure = measureOf(i.unit)
                let amount = (i.unit == .tbsp ? i.amount * 3 : i.amount) * k
                let key = sameName(i.name)
                let slot = "\(key)|\(measure.rawValue)"
                if let n = at[slot] {
                    out[n].need += amount
                } else {
                    at[slot] = out.count
                    out.append(Need(key: key, measure: measure, name: i.name, need: amount))
                }
            }
        }
        return out
    }

    /// What cooking `meal` takes from `kitchen`. Only g, ml and item measures are taken, never a spoonful;
    /// candidates share the name and the unit, earliest use-by first (none last), then fridge, cupboard, freezer, then
    /// oldest, then id. `servings` is the servings eaten today out of the recipe's, so a two-day breakfast takes one
    /// day's worth (the plan's fix; master, and nil here, take the whole recipe). `maxItems` is 15 in a household,
    /// one transaction's documents less the plan; an ingredient past it is kept.
    public static func recipeTakes(_ meal: PlannedMeal, kitchen: [KitchenEntry], servings: Double? = nil, maxItems: Int? = nil)
        -> RecipeTakes
    {
        var held: [String: [KitchenEntry]] = [:]
        for k in kitchen { held[sameName(k.item.name), default: []].append(k) }
        let scale: (PlannedMeal) -> Double = { m in
            guard let servings, let made = m.servings, made > 0 else { return 1 }
            return min(1, max(0, servings / Double(made)))
        }
        var out = RecipeTakes()
        var taken = Set<String>()
        for e in needs([meal], scale: scale) {
            guard let unit = heldIn(e.measure) else { continue }
            let named = held[e.key] ?? []
            let from = named.filter { $0.item.unit == unit && !taken.contains($0.id) }.sorted(by: takeOrder)
            func gap(_ kind: GapKind, _ have: Double = 0) -> Gap {
                Gap(name: e.name, kind: kind, measure: e.measure, need: e.need, have: have)
            }
            if named.isEmpty {
                out.gaps.append(gap(.missing))
                continue
            }
            if from.isEmpty || maxItems.map({ out.uses.count >= $0 }) == true {
                out.gaps.append(gap(.kept))
                continue
            }
            var left = e.need
            var got = 0.0
            for k in from {
                if left <= 1e-9 { break }
                if let maxItems, out.uses.count >= maxItems { break }
                let amount = k.item.amount ?? 0
                let take = amount < left ? amount : left
                out.uses.append((k.id, take))
                taken.insert(k.id)
                got += take
                left -= take
            }
            if left > 1e-9 { out.gaps.append(gap(.short, got)) }
        }
        return out
    }

    /// `_takeOrder` on master.
    static func takeOrder(_ a: KitchenEntry, _ b: KitchenEntry) -> Bool {
        let ua = a.item.useBy ?? "9999", ub = b.item.useBy ?? "9999"
        if ua != ub { return ua < ub }
        func place(_ p: KitchenPlace) -> Int {
            switch p {
            case .fridge: 0
            case .cupboard: 1
            case .freezer: 2
            }
        }
        if place(a.item.place) != place(b.item.place) { return place(a.item.place) < place(b.item.place) }
        if a.createdAtMs != b.createdAtMs { return a.createdAtMs < b.createdAtMs }
        return utf16Less(a.id, b.id)
    }

    /// `useFirstDays` and `useFirstMost` on master: items whose use-by falls from `today` to two days on, soonest
    /// first, then by name as Dart compares it, at most three.
    public static func useFirst(_ kitchen: [KitchenEntry], today: DayKey, days: Int = 2, most: Int = 3) -> [KitchenEntry] {
        let last = today.adding(days: days).text
        return Array(
            kitchen.filter { e in e.item.useBy.map { $0 >= today.text && $0 <= last } ?? false }
                .sorted { a, b in
                    a.item.useBy != b.item.useBy ? a.item.useBy! < b.item.useBy! : utf16Less(a.item.name, b.item.name)
                }
                .prefix(most))
    }

    /// `ShopMeasure.of` on master: tsp and tbsp are both a spoonful.
    public static func measureOf(_ unit: IngredientUnit) -> ShopMeasure {
        switch unit {
        case .g: .g
        case .ml: .ml
        case .item: .item
        case .tsp, .tbsp: .spoon
        }
    }

    /// `ShopMeasure.kitchen`: the unit the kitchen holds it in; nil for a spoonful, which it never counts.
    public static func heldIn(_ measure: ShopMeasure) -> KitchenUnit? {
        switch measure {
        case .g: .g
        case .ml: .ml
        case .item: .item
        case .spoon: nil
        }
    }

    /// Dart's `String.compareTo`: UTF-16 code units in order.
    static func utf16Less(_ a: String, _ b: String) -> Bool { a.utf16.lexicographicallyPrecedes(b.utf16) }
}
