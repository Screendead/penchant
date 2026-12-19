import Foundation
import Store

/// `checkIn.answer`: the one check-in, 0 to 5. The record's id is `{uid}_{promptId}`, so an answer given twice
/// lands on one record and two people's prompts never share one; the rules allow no update, so a second answer in
/// the window deletes the first and writes again.
public enum CheckInAnswer: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var promptId: String
        public var promptedAt: Date
        public var closesAt: Date
        public var urge: Int64
        public init(promptId: String, promptedAt: Date, closesAt: Date, urge: Int64) {
            self.promptId = promptId
            self.promptedAt = promptedAt
            self.closesAt = closesAt
            self.urge = urge
        }
    }

    public static let id = ActionID("checkIn.answer")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.need("checkIn"), .route("checkIn"), .coach]
    public static let schema = Schema.object(
        properties: [
            ("promptId", .string(minUTF16: 1, maxUTF16: 100, pattern: "^[A-Za-z0-9_-]+$")),
            ("promptedAt", RecordRules.at), ("closesAt", RecordRules.at), ("urge", .integer(minimum: 0, maximum: 5)),
        ], required: ["promptId", "promptedAt", "closesAt", "urge"])
    public static let codes: [RefusalCode] = [.shape, .closed, .future, .locked]

    public static func recordID(person: String, promptID: String) -> String { "\(person)_\(promptID)" }

    /// The prompt a check-in record answers; the id itself for a record the frozen app wrote.
    public static func promptID(ofRecord id: String, person: String) -> String {
        id.hasPrefix(person + "_") ? String(id.dropFirst(person.count + 1)) : id
    }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        if i.promptedAt > ctx.now { return [.future] }
        if ctx.now > i.closesAt { return [.closed] }
        return []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        let id = recordID(person: ctx.person, promptID: i.promptId)
        let ref = RecordRef(.checkIns, id)
        let old = try await journal.record(.checkIns, id: id)
        let content = JSONObject([
            "strength": .int(i.urge), "promptedAt": .int(RecordRules.ms(i.promptedAt)),
            "zone": .string(ctx.timeZone.identifier),
            "answeredVia": .string(ctx.via == .sheet ? CheckInVia.sheet.rawValue : CheckInVia.notification.rawValue),
        ])
        let create = try Writes.createRecord(
            .checkIns, id: id, ownerID: ctx.person, createdAt: ctx.now, content: content, sealer: sealer)
        guard let old else { return Change(writes: [create], refs: [ref], undo: [.deleteRecord(ref)]) }
        // Undo of a second answer puts the first back: delete, then the record as it was.
        return Change(
            writes: [Writes.delete(.checkIns, id: id), create], refs: [ref],
            undo: old.locked ? nil : [.deleteRecord(ref), .restoreRecord(old, exists: false)])
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        i.urge == 0 ? "Check-in saved: no urge." : "Check-in saved: urge \(i.urge) of 5."
    }

    public static func words(_ code: RefusalCode) -> String? {
        code == .closed ? "This check-in has closed." : RecordRules.words(code, thing: "check-in")
    }
}
