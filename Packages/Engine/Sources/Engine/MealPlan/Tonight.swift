import Foundation
import Store

/// Tonight's dinner, for the Need, Food's headline and Today's "next" line.
public struct Tonight: Equatable, Sendable {
    public var ref: PlannedMealRef
    public var meal: PlannedMeal
    /// The id of the plan document the dinner is in.
    public var planID: String
    public var useFirst: [KitchenEntry]
    /// In a household: the stored cooks, as uids.
    public var cooks: [String]
    /// The person has logged it, whoever marked it cooked.
    public var eaten: Bool
    /// Some of it is theirs, with figures to log.
    public var theirs: Bool

    /// "I had this" is still to say.
    public var waits: Bool { theirs && !eaten }

    /// `tonightOf` on master, for anyone with a plan: the newest plan's first dinner on `today` that is not a
    /// child's alone. `log` is the person's meals, `uid` theirs.
    public static func of(
        plans: [(id: String, plan: MealPlan)], kitchen: [KitchenEntry], log: [(id: String, meal: Meal)] = [], uid: String = "", today: DayKey
    ) -> Tonight? {
        for (id, plan) in plans.sorted(by: { ($0.plan.weekStart, $0.plan.atMs) > ($1.plan.weekStart, $1.plan.atMs) }) {
            guard let day = plan.days.first(where: { $0.day == today.text }),
                let meal = day.meals.first(where: { $0.slot == .dinner && !$0.childOnly })
            else { continue }
            return Tonight(
                ref: PlannedMealRef(week: plan.weekStart, day: day.day, slot: .dinner, name: meal.name), meal: meal, planID: id,
                useFirst: KitchenTake.useFirst(kitchen, today: today), cooks: meal.cooks,
                eaten: meal.had(on: today, in: log) != nil, theirs: meal.servings(for: uid) != nil && plan.cookedOf(meal)?.per != nil)
        }
        return nil
    }
}

/// A dish the person has planned before, for the by-hand picker's "Dishes you've had" (the Cookbook page is cut;
/// `cookbook.dart` on master).
public struct DishHad: Equatable, Sendable, Identifiable {
    public var id: String { sameName(meal.name) }
    public var meal: PlannedMeal
    public var planned: Int
    public var made: Int
    public var lastMadeMs: Int64?
}

public enum DishesHad {
    public static let weeks = 52

    /// One plan a week (the later set), days after `today` and leftovers left out, grouped by `sameName` whatever
    /// the slot, the latest day's meal kept. A dish a child on the plan may not have is the caller's to filter
    /// through `MilkLadder.allows`.
    public static func of(_ plans: [MealPlan], today: DayKey) -> [DishHad] {
        let oldest = today.adding(days: -7 * weeks)
        var weekly: [String: MealPlan] = [:]
        for p in plans {
            guard let start = DayKey(parsing: p.weekStart), start >= oldest else { continue }
            if let had = weekly[p.weekStart], had.atMs > p.atMs { continue }
            weekly[p.weekStart] = p
        }
        var dishes: [String: (dish: DishHad, day: String)] = [:]
        for p in weekly.values.sorted(by: { $0.weekStart < $1.weekStart }) {
            for d in p.days where d.day <= today.text {
                for m in d.meals where m.leftover == nil {
                    let key = sameName(m.name)
                    var t = dishes[key] ?? (DishHad(meal: m, planned: 0, made: 0, lastMadeMs: nil), d.day)
                    t.dish.planned += 1
                    if d.day >= t.day {
                        t.dish.meal = m
                        t.day = d.day
                    }
                    if let made = m.made {
                        t.dish.made += 1
                        t.dish.lastMadeMs = max(t.dish.lastMadeMs ?? made.atMs, made.atMs)
                    }
                    dishes[key] = t
                }
            }
        }
        return dishes.values.map(\.dish).sorted { a, b in
            let x = sameName(a.meal.name), y = sameName(b.meal.name)
            return x != y ? x < y : MealSlotOrder.index(a.meal.slot) < MealSlotOrder.index(b.meal.slot)
        }
    }
}

enum MealSlotOrder {
    static func index(_ s: MealSlot) -> Int { [MealSlot.breakfast, .lunch, .dinner, .snack].firstIndex(of: s)! }
}
