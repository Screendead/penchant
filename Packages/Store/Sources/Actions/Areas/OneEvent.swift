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
/// meal item's, the count is the entry's, and the item names the entry. A meal's id is its first entry's, so a change to
/// either finds the other. An older app's coach gave them ids of their own: there only the meal finds its entries.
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

    struct Made {
        var change = Change(writes: [], refs: [], undo: [])
        /// By the item's place in the list.
        var links: [Int: [ItemCount]] = [:]
        /// Entries this made; one it joined may have a meal of its own name.
        var fresh: Set<String> = []
        var first: String? { links.sorted { $0.key < $1.key }.first?.value.first { fresh.contains($0.entry) }?.entry }
    }

    /// The entries `items` count as, all at `at`.
    static func entries(
        _ items: [(offset: Int, element: MealItemInput)], at: Date, in journal: Journal, ctx: ActionContext, sealer: Sealer
    ) async throws -> Made {
        var made = Made()
        for (n, item) in items {
            for count in item.counts ?? [] {
                guard let habit = try await journal.habit(id: count.habitId) else { throw UndoGone() }
                if let id = count.entry, let there = try await journal.entry(id: id), there.viceID == count.habitId, !there.locked {
                    let was = value(there)
                    if was > 0, abs(was - count.quantity) > 0.005 { try follow(there, by: count.quantity / was, sealer: sealer, in: &made.change) }
                    made.links[n, default: []].append(ItemCount(habit: count.habitId, amount: count.quantity, entry: id))
                    continue
                }
                var entry = EntryLog.Input(
                    habitId: count.habitId, quantity: count.quantity, at: at, tags: count.tags, note: count.note)
                (entry.abv, entry.caffeineMg) = strength(item, count.quantity, habit)
                let logged = try await EntryLog.apply(entry, in: journal, ctx: ctx, sealer: sealer)
                made.change.writes += logged.writes
                made.change.refs += logged.refs
                made.change.undo? += logged.undo ?? []
                guard let id = logged.refs.first?.id else { continue }
                made.fresh.insert(id)
                made.links[n, default: []].append(ItemCount(habit: count.habitId, amount: count.quantity, entry: id))
            }
        }
        return made
    }

    /// How strong this one was, for a habit that keeps a strength; nil leaves the habit's own.
    static func strength(_ item: MealItemInput, _ quantity: Double, _ habit: Habit) -> (abv: Double?, caffeineMg: Double?) {
        guard let kept = habit.strength, quantity > 0 else { return (nil, nil) }
        if kept.unit == .mg {
            let mg = (item.nutrients?[Nutrient.caffeineMg.rawValue] ?? 0) / quantity
            return (nil, mg > 0 && mg <= Limits.maxCaffeineMg ? mg.rounded() : nil)
        }
        guard let serving = kept.servingMl, serving > 0 else { return (nil, nil) }
        let abv = (item.nutrients?[Nutrient.alcoholG.rawValue] ?? 0) / quantity / pureAlcoholGramsPerMl / serving * 100
        return (abv > 0 && abv <= Limits.maxAbv ? (abv * 10).rounded() / 10 : nil, nil)
    }

    /// The meal `entryID` shares an event with, and the item that names it.
    static func meal(of entryID: String, in journal: Journal) async throws -> (record: SealedRecord, content: JSONObject, meal: Meal, item: Int)? {
        guard let (record, content, meal) = try await MealRules.existing(entryID, in: journal),
            let item = meal.items.firstIndex(where: { ($0.counts ?? []).contains { $0.entry == entryID } })
        else { return nil }
        return (record, content, meal, item)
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

    /// An entry follows its food: `k` times as many, or at a new time.
    static func follow(_ entry: Entry, by k: Double? = nil, at: Date? = nil, sealer: Sealer, in change: inout Change) throws {
        guard k != nil || at != nil else { return }
        let measure = k.map { EntryRules.measure((value(entry) * $0 * 100).rounded() / 100).stored(keepAmount: entry.amount != nil) }
        change.writes.append(try Writes.updateEntry(id: entry.id, measure: measure, createdAt: at, content: nil, sealer: sealer))
        change.refs.append(RecordRef(.activities, entry.id))
        change.undo?.append(.restoreEntry(previous: entry, measure: k != nil, time: at != nil, content: false))
    }

    /// The food follows its entry, changed to `quantity` or moved to `at`: as much more of it, and a meal of that one
    /// thing moves with it. What else the item counts as follows too.
    static func foodFollows(
        _ entry: Entry, quantity: Double?, at: Date?, in journal: Journal, ctx: ActionContext, sealer: Sealer, change: inout Change
    ) async throws {
        guard let (record, stored, meal, n) = try await meal(of: entry.id, in: journal) else { return }
        let was = value(entry)
        let k = quantity.flatMap { $0 == was || was <= 0 ? nil : $0 / was }
        let moved = meal.items.count == 1 ? at : nil
        guard k != nil || moved != nil else { return }
        var content = k.map { scaled(stored, item: n, by: $0) } ?? stored
        if let moved {
            content["day"] = .string(ctx.day(of: moved).text)
            content["time"] = .string(MealRules.clock(moved, ctx: ctx))
        }
        // More than a meal can hold leaves the meal as it was: the count is still right.
        guard MealRules.readable(content) else { return }
        change.writes.append(try Writes.updateRecord(.meals, id: record.id, content: content, sealer: sealer))
        change.refs.append(RecordRef(.meals, record.id))
        change.undo?.append(.restoreRecord(record, exists: true))
        for count in meal.items[n].counts ?? [] where count.entry != entry.id {
            if let other = try await journal.entry(id: count.entry) { try follow(other, by: k, at: moved, sealer: sealer, in: &change) }
        }
    }

    /// The food of a deleted entry goes with it, and the meal when that was all it held. Food another habit still counts
    /// stays, without this count.
    static func foodGoes(_ entryID: String, in journal: Journal, sealer: Sealer, change: inout Change) async throws {
        guard let (record, stored, meal, n) = try await meal(of: entryID, in: journal) else { return }
        let left = (meal.items[n].counts ?? []).filter { $0.entry != entryID }
        change.refs.append(RecordRef(.meals, record.id))
        if left.isEmpty, meal.items.count == 1 {
            change.writes.append(Writes.delete(.meals, id: record.id))
            change.undo?.append(.restoreRecord(record, exists: false))
            return
        }
        var content = stored
        if left.isEmpty {
            var items = stored["items"]?.array ?? []
            items.remove(at: n)
            content["items"] = .array(items)
        } else {
            content = MealRules.linked(stored, [n: left])
        }
        change.writes.append(try Writes.updateRecord(.meals, id: record.id, content: content, sealer: sealer))
        change.undo?.append(.restoreRecord(record, exists: true))
    }

    /// Deletes `entries`, each to be made again by Undo; a locked one's content is unknown here, so it stays.
    static func delete(_ entries: [Entry], from change: inout Change) {
        for entry in entries where !entry.locked {
            change.writes.append(Writes.delete(.activities, id: entry.id))
            change.refs.append(RecordRef(.activities, entry.id))
            change.undo?.append(.recreateEntry(entry))
        }
    }

    /// `items[n]` of a stored meal, `by` times as much of it: its amount, its figures and what it counts as.
    static func scaled(_ content: JSONObject, item n: Int, by k: Double) -> JSONObject {
        var content = content
        guard var items = content["items"]?.array, items.indices.contains(n), var item = items[n].object else { return content }
        func times(_ v: JSONValue?) -> JSONValue? { v?.number.map { MealRules.number((($0 * k) * 100).rounded() / 100) } }
        if let amount = times(item["amount"]) { item["amount"] = amount }
        if let figures = item["nutrients"]?.object {
            var next = figures
            for name in figures.keys { if let v = times(figures[name]) { next[name] = v } }
            item["nutrients"] = .object(next)
        }
        item["counts"] = item["counts"]?.array.map { counts in
            .array(counts.map { count in
                guard var o = count.object, let amount = times(o["amount"]) else { return count }
                o["amount"] = amount
                return .object(o)
            })
        }
        items[n] = .object(item)
        content["items"] = .array(items)
        return content
    }
}
