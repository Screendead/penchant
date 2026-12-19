import Foundation
import Store

/// `urge.log`: an urge for one habit, 1 to 5. The rules need the habit: an urge names an owned `viceID`.
public enum UrgeLog: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var habitId: String
        public var level: Int64
        /// Nil: now.
        public var at: Date?
        public init(habitId: String, level: Int64, at: Date? = nil) {
            self.habitId = habitId
            self.level = level
            self.at = at
        }
    }

    /// The strength scale in words, 1 first: the flow's rows and the receipt say the same.
    public static let strengthWords = ["Faint", "Mild", "Strong", "Very strong", "Overwhelming"]

    /// "very strong"; nil off the scale.
    public static func strengthWord(_ level: Int64) -> String? {
        guard level >= Limits.minUrge, level <= Limits.maxUrge else { return nil }
        return strengthWords[Int(level - Limits.minUrge)].lowercased()
    }

    public static let id = ActionID("urge.log")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("log.urge"), .coach]
    public static let schema = Schema.object(
        properties: [
            ("habitId", RecordRules.id), ("level", .integer(minimum: Limits.minUrge, maximum: Limits.maxUrge)),
            ("at", RecordRules.at),
        ], required: ["habitId", "level"])
    public static let codes: [RefusalCode] = [.shape, .unknownHabit, .archived, .future]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        guard let h = try await journal.habit(id: i.habitId) else { return [.unknownHabit] }
        if h.archived { return [.archived] }
        if let at = i.at, at > ctx.now { return [.future] }
        return []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        let id = ctx.newID()
        let content = JSONObject(["strength": .int(i.level), "zone": .string(ctx.timeZone.identifier)])
        let write = try Writes.createRecord(
            .urges, id: id, ownerID: ctx.person, createdAt: i.at ?? ctx.now, content: content,
            plain: [("viceID", .value(.string(i.habitId)))], sealer: sealer)
        let ref = RecordRef(.urges, id)
        return Change(writes: [write], refs: [ref], undo: [.deleteRecord(ref)])
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        let strength = strengthWord(i.level) ?? "\(i.level) of 5"
        let article = strength.first.map { "aeiou".contains($0) } == true ? "an" : "a"
        return "Logged \(article) \(strength) urge for \(Wording.name(try await journal.habit(id: i.habitId)))"
            + Wording.when(i.at ?? ctx.now, ctx: ctx) + "."
    }

    public static func words(_ code: RefusalCode) -> String? { RecordRules.words(code, thing: "urge") }
}

/// `urge.resolve`: "Still there?" answered.
public enum UrgeResolve: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var urgeId: String
        /// `passed`, `stillThere` or `hadOne`.
        public var outcome: String
        public init(urgeId: String, outcome: UrgeOutcome) {
            self.urgeId = urgeId
            self.outcome = outcome.rawValue
        }
    }

    public static let id = ActionID("urge.resolve")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.need("stillThere"), .route("urge.row"), .coach]
    public static let schema = Schema.object(
        properties: [("urgeId", RecordRules.id), ("outcome", .string(values: ["passed", "stillThere", "hadOne"]))],
        required: ["urgeId", "outcome"])
    public static let codes: [RefusalCode] = [.shape, .gone, .locked]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        try await RecordRules.existing(.urges, i.urgeId, in: journal).1
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        guard let old = try await RecordRules.existing(.urges, i.urgeId, in: journal).0, var content = old.opened
        else { throw UndoGone() }
        content["outcome"] = .string(i.outcome)
        content["outcomeAt"] = .int(RecordRules.ms(ctx.now))
        let write = try Writes.updateRecord(.urges, id: old.id, content: content, sealer: sealer)
        return Change(writes: [write], refs: [RecordRef(.urges, old.id)], undo: [.restoreRecord(old, exists: true)])
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        switch UrgeOutcome(rawValue: i.outcome) {
        case .passed: "Saved: the urge passed."
        case .hadOne: "Saved: you had one."
        default: "Saved: the urge is still there."
        }
    }

    public static func words(_ code: RefusalCode) -> String? { RecordRules.words(code, thing: "urge") }
}
