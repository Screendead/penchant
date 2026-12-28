import Foundation
import Store

/// What something eaten or drunk counts as: one entry of a habit, with what was going on.
public struct MealCountInput: Codable, Sendable, Equatable {
    public var habitId: String
    public var quantity: Double
    public var tags: [String]?
    public var note: String?
    /// An entry already logged that this is: the food joins it, and no other is made.
    public var entry: String?

    public init(habitId: String, quantity: Double, tags: [String]? = nil, note: String? = nil, entry: String? = nil) {
        self.entry = entry
        self.habitId = habitId
        self.quantity = quantity
        self.tags = tags
        self.note = note
    }

    static let schema = Schema.object(
        properties: [
            ("habitId", HabitRules.idSchema), ("quantity", EntryRules.quantity), ("tags", EntryRules.tags),
            ("note", EntryRules.note), ("entry", RecordRules.id),
        ], required: ["habitId", "quantity"])
}

/// A drink that is food and a habit's entry is one event (`docs/fitness/one-event.md` on `master`): the figures are the
/// meal item's, the count is the entry's, and the item names the entry. `EventDesk` works out what each step does.
enum OneEvent {
    static let pureAlcoholGramsPerMl = 0.789

    /// Every habit named may be logged to.
    static func codes(_ items: [MealItemInput], in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        for count in items.flatMap({ $0.counts ?? [] }) {
            let found = try await journal.habit(id: count.habitId)
            guard let found else { return [.unknownHabit] }
            if found.archived { return [.archived] }
            if found.locked { return [.locked] }
        }
        return []
    }

    /// The entries a meal's items name that are still there.
    static func entries(of meal: Meal, in journal: Journal) async throws -> [Entry] {
        var out: [Entry] = []
        for id in meal.items.flatMap({ ($0.counts ?? []).map(\.entry) }) where !out.contains(where: { $0.id == id }) {
            if let entry = try await journal.entry(id: id) { out.append(entry) }
        }
        return out
    }

    static func value(_ entry: Entry) -> Double { Measure(quantity: Int(entry.quantity), amount: entry.amount).value }
}
