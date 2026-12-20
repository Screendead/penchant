import Foundation

/// `sameName` on master: trimmed, runs of whitespace made one space, lowercased. How a dish, an ingredient and a
/// kitchen item are first matched by name.
public func sameName(_ name: String) -> String {
    name.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
}

/// One meal of a plan. The frozen app's meal has no id and refuses a new key, so a meal is named as master's
/// `SlotRef` names it (week, day, slot, name) and its id is derived: the calendar link, the plan's `MealExtras`
/// and `mealPlan.had` all carry `id`, never the dish's name.
public struct PlannedMealRef: Hashable, Sendable {
    /// The plan's Monday, `yyyy-MM-dd`.
    public var week: String
    public var day: String
    public var slot: MealSlot
    public var name: String

    public init(week: String, day: String, slot: MealSlot, name: String) {
        self.week = week
        self.day = day
        self.slot = slot
        self.name = name
    }

    /// `<day>.<slot>.<8 hex of FNV-1a 32 over sameName's UTF-8>`: stable across phones and launches, and holds
    /// nothing of the dish. Renaming a dish makes a new meal, as on master.
    public var id: String {
        var hash: UInt32 = 2_166_136_261
        for byte in sameName(name).utf8 {
            hash ^= UInt32(byte)
            hash = hash &* 16_777_619
        }
        let hex = String(hash, radix: 16)
        return "\(day).\(slot.rawValue).\(String(repeating: "0", count: 8 - hex.count))\(hex)"
    }

    /// Every meal of `plan` with its ref, in the plan's order.
    public static func all(in plan: MealPlan) -> [(ref: PlannedMealRef, meal: PlannedMeal)] {
        plan.days.flatMap { day in
            day.meals.map { (PlannedMealRef(week: plan.weekStart, day: day.day, slot: $0.slot, name: $0.name), $0) }
        }
    }

    /// The meal of `plan` with `id`: the first, where two of a day's meals share a slot and a name.
    public static func find(_ id: String, in plan: MealPlan) -> (ref: PlannedMealRef, meal: PlannedMeal)? {
        all(in: plan).first { $0.ref.id == id }
    }
}
