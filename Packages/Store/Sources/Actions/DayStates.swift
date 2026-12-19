import Foundation
import Store

/// `day.markClean`: "Nothing" for a day, saved so the models read it as a day with none, not a gap. Names the
/// habits it covers; every habit when none are named.
public enum DayMarkClean: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var day: String
        public var habitIds: [String]?
        public init(day: String, habitIds: [String]? = nil) {
            self.day = day
            self.habitIds = habitIds
        }
    }

    public static let id = ActionID("day.markClean")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.need("yesterdaysGaps"), .coach]
    public static let schema = Schema.object(
        properties: [("day", RecordRules.day), ("habitIds", .array(items: RecordRules.id, maxItems: 100))],
        required: ["day"])
    public static let codes: [RefusalCode] = [.shape, .future, .hasEntries, .unknownHabit, .locked]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        guard let day = DayKey(parsing: i.day) else { return [.shape] }
        if day > ctx.today { return [.future] }
        let habits = Set(try await journal.habits().map(\.id))
        if let ids = i.habitIds, !ids.allSatisfy(habits.contains) { return [.unknownHabit] }
        let logged = ctx.loggedOn(day)
        if !logged.isDisjoint(with: i.habitIds.map(Set.init) ?? habits) { return [.hasEntries] }
        if try await existing(day, in: journal, ctx: ctx)?.locked == true { return [.locked] }
        return []
    }

    /// Check and apply read the same source: a wrong miss in apply would create over an existing mark.
    static func existing(_ day: DayKey, in journal: Journal, ctx: ActionContext) async throws -> SealedRecord? {
        if let listened = ctx.dayStateOn { return listened(day) }
        return try await journal.record(.dayStates, id: DayState.id(ownerID: ctx.person, day: day))
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        guard let day = DayKey(parsing: i.day) else { throw UndoGone() }
        let id = DayState.id(ownerID: ctx.person, day: day)
        let ref = RecordRef(.dayStates, id)
        let content = DayState.content(clean: i.habitIds, via: ctx.via.rawValue)
        if let old = try await existing(day, in: journal, ctx: ctx) {
            let write = try Writes.updateRecord(.dayStates, id: id, content: content, sealer: sealer)
            return Change(writes: [write], refs: [ref], undo: [.restoreRecord(old, exists: true)])
        }
        let write = try Writes.createRecord(
            .dayStates, id: id, ownerID: ctx.person, createdAt: ctx.now, content: content,
            plain: [("day", .value(.string(day.text)))], sealer: sealer)
        return Change(writes: [write], refs: [ref], undo: [.deleteRecord(ref)])
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        let day = DayKey(parsing: i.day).map { Wording.day($0, ctx: ctx) } ?? i.day
        return "Saved: nothing to add for \(day)."
    }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .hasEntries: "That day already has an entry for one of those habits."
        default: RecordRules.words(code, thing: "day")
        }
    }
}
