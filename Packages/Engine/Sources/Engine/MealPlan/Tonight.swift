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

    public var eaten: Bool { meal.made != nil }

    /// `tonightOf` on master, for anyone with a plan: the newest plan's first dinner on `today` that is not a
    /// child's alone.
    public static func of(plans: [(id: String, plan: MealPlan)], kitchen: [KitchenEntry], today: DayKey) -> Tonight? {
        for (id, plan) in plans.sorted(by: { ($0.plan.weekStart, $0.plan.atMs) > ($1.plan.weekStart, $1.plan.atMs) }) {
            guard let day = plan.days.first(where: { $0.day == today.text }),
                let meal = day.meals.first(where: { $0.slot == .dinner && !$0.childOnly })
            else { continue }
            return Tonight(
                ref: PlannedMealRef(week: plan.weekStart, day: day.day, slot: .dinner, name: meal.name), meal: meal, planID: id,
                useFirst: KitchenTake.useFirst(kitchen, today: today), cooks: meal.cooks)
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
    public static func of(_ plans: [MealPlan], today: DayKey) -> [DishHad] { [] }
}
