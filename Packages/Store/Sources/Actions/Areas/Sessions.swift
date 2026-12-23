import Foundation
import Store

extension ActionArea {
    /// UI-only until the coach's train variant (S4) carries these tools and their fixture cases.
    /// `session.end`, `session.feedback`, `session.morningCheck`: `trainingSessions` documents. The live ops (start,
    /// pause, resume, next, set done, decide) store nothing; the app's session host applies them.
    static var sessions: ActionArea {
        ActionArea(
            actions: [SessionEnd.self, SessionFeedbackSave.self, SessionMorningCheck.self],
            what: [
                (SessionEnd.id, "A finished session"), (SessionFeedbackSave.id, "How a session went"),
                (SessionMorningCheck.id, "How you felt the morning after"),
            ])
    }
}

enum SessionRules {
    static let logID = Schema.string(minUTF16: 1, maxUTF16: 128, pattern: "^[A-Za-z0-9_-]+$")
    static let felt = Schema.string(values: Felt.allCases.map(\.rawValue))

    static func stored(_ id: String, in journal: Journal) async throws -> (SealedRecord, SessionLog)? {
        guard let record = try await journal.record(.trainingSessions, id: id), let log = record.sessionLog else {
            return nil
        }
        return (record, log)
    }

    static func update(_ log: SessionLog, record: SealedRecord, sealer: Sealer) throws -> Change {
        let write = try Writes.updateRecord(.trainingSessions, id: log.id, content: log.json, sealer: sealer)
        let ref = RecordRef(.trainingSessions, log.id)
        return Change(writes: [write], refs: [ref], undo: [.restoreRecord(record, exists: true)])
    }
}

/// `session.end` (alias `end_session`): saves the log the player's run made, as master's `recordSessionLog` does:
/// created at its `loggedAt`, with the zone it was logged in.
public enum SessionEnd: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var id: String
        /// The log's content as `SessionLog.json` encodes it.
        public var content: String
        public init(id: String, content: String) {
            self.id = id
            self.content = content
        }

        public init(_ log: SessionLog) {
            self.init(id: log.id, content: String(decoding: JSON.encode(log.json), as: UTF8.self))
        }
    }

    public static let id = ActionID("session.end")
    public static let policy = ApplyPolicy.uiOnly
    public static let entryPoints: [EntryPoint] = [.route("player")]
    public static let schema = Schema.object(
        properties: [("id", SessionRules.logID), ("content", .string(minUTF16: 2, maxUTF16: 16000))],
        required: ["id", "content"])
    public static let codes: [RefusalCode] = [.shape, .already]

    static func log(_ i: Input) -> SessionLog? {
        guard let o = (try? JSON.decode(Data(i.content.utf8)))?.object else { return nil }
        return SessionLog.read(id: i.id, o)
    }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        guard log(i) != nil else { return [.shape] }
        return try await journal.record(.trainingSessions, id: i.id) == nil ? [] : [.already]
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        guard var log = log(i) else { throw WriteRefusal.badShape }
        if log.zone == nil { log.zone = ctx.timeZone.identifier }
        let createdAt = log.loggedAtMs.map { Date(timeIntervalSince1970: Double($0) / 1000) } ?? ctx.now
        let write = try Writes.createRecord(
            .trainingSessions, id: log.id, ownerID: ctx.person, createdAt: createdAt, content: log.json, sealer: sealer)
        let ref = RecordRef(.trainingSessions, log.id)
        return Change(writes: [write], refs: [ref], undo: [.deleteRecord(ref)])
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        let title = log(i)?.served?.spec.title
        return title.map { "Saved \($0)." } ?? "Saved the session."
    }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .already: "That session is already saved."
        default: RecordRules.words(code, thing: "session")
        }
    }
}

/// `session.feedback`: how it went, straight after. "Nothing to report" saves `fine`, so the log has its word and
/// the old app's debrief stops asking (`saidAnything`).
public enum SessionFeedbackSave: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var logID: String
        public var felt: String?
        /// Borg 6 to 20.
        public var effort: Int64?
        /// 1 (hated it) to 5 (loved it).
        public var enjoy: Int64?
        public var note: String?
        public init(logID: String, felt: Felt? = nil, effort: Int64? = nil, enjoy: Int64? = nil, note: String? = nil) {
            self.logID = logID
            self.felt = felt?.rawValue
            self.effort = effort
            self.enjoy = enjoy
            self.note = note
        }
    }

    public static let id = ActionID("session.feedback")
    public static let policy = ApplyPolicy.now(undo: 0)
    public static let entryPoints: [EntryPoint] = [.route("session.feedback"), .need("sessionFeedback"), .coach]
    public static let schema = Schema.object(
        properties: [
            ("logID", SessionRules.logID), ("felt", SessionRules.felt),
            ("effort", .integer(minimum: SessionLog.minEffort, maximum: SessionLog.maxEffort, refusal: .amount)),
            ("enjoy", .integer(minimum: 1, maximum: 5, refusal: .amount)),
            ("note", .string(minUTF16: 1, maxUTF16: 500)),
        ], required: ["logID"])
    public static let codes: [RefusalCode] = [.shape, .amount, .gone, .locked]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        guard let record = try await journal.record(.trainingSessions, id: i.logID) else { return [.gone] }
        return record.locked ? [.locked] : record.sessionLog == nil ? [.gone] : []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        guard let (record, stored) = try await SessionRules.stored(i.logID, in: journal) else {
            throw WriteRefusal.badShape
        }
        var log = stored
        let nothing = i.felt == nil && i.effort == nil && i.enjoy == nil && i.note == nil
        log.feltAfter = nothing ? .fine : i.felt.flatMap(Felt.init(rawValue:)) ?? log.feltAfter
        if let e = i.effort { log.effort = Int(e) }
        if let n = i.note, !n.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { log.note = n }
        if let e = i.enjoy {
            var fb = log.feedback ?? SessionFeedback()
            fb.enjoy = Int(e)
            log.feedback = fb
        }
        return try SessionRules.update(log, record: record, sealer: sealer)
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        "Saved how it went."
    }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .amount: "That answer can't be saved. Pick another."
        default: RecordRules.words(code, thing: "session")
        }
    }
}

/// `session.morningCheck`: how the body feels the next morning, kept as master's `feltNextDay` and the time of the
/// answer, which stays when the same answer is given again (`updateSessionLog`).
public enum SessionMorningCheck: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var logID: String
        public var felt: String
        public init(logID: String, felt: Felt) {
            self.logID = logID
            self.felt = felt.rawValue
        }
    }

    public static let id = ActionID("session.morningCheck")
    public static let policy = ApplyPolicy.uiOnly
    public static let entryPoints: [EntryPoint] = [
        .route("session.morningCheck"), .need("nextMorningCheck"),
    ]
    public static let schema = Schema.object(
        properties: [("logID", SessionRules.logID), ("felt", SessionRules.felt)], required: ["logID", "felt"])
    public static let codes: [RefusalCode] = [.shape, .gone, .locked]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        guard let record = try await journal.record(.trainingSessions, id: i.logID) else { return [.gone] }
        return record.locked ? [.locked] : record.sessionLog == nil ? [.gone] : []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        guard let (record, stored) = try await SessionRules.stored(i.logID, in: journal),
            let felt = Felt(rawValue: i.felt)
        else { throw WriteRefusal.badShape }
        var log = stored
        if log.feltNextDay != felt || log.feltNextDayAtMs == nil { log.feltNextDayAtMs = RecordRules.ms(ctx.now) }
        log.feltNextDay = felt
        return try SessionRules.update(log, record: record, sealer: sealer)
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        "Saved how you feel today."
    }

    public static func words(_ code: RefusalCode) -> String? { RecordRules.words(code, thing: "session") }
}
