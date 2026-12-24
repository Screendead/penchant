import Foundation
import Store

extension ActionArea {
    /// `session.fixSet` and `session.deleteLog`: corrections to a `trainingSessions` log after the fact.
    static var sessionRecord: ActionArea {
        ActionArea(
            actions: [SessionFixSet.self, SessionDeleteLog.self],
            what: [(SessionFixSet.id, "A corrected set"), (SessionDeleteLog.id, "Deleting a session")])
    }
}

enum SessionRecordRules {
    static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .fits: "Reps go up to 500, loads up to 1000 kg and holds up to an hour."
        default: RecordRules.words(code, thing: "session")
        }
    }
}

/// `session.fixSet`: set `set` (from 0) of the step at `step` put right, added after the step's last set when it had
/// fewer, or taken out with `notDone`. The log's other content is rewritten exactly as stored, so keys this build
/// does not read (an outside workout's `distanceM`) survive.
public enum SessionFixSet: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var logId: String
        public var step: Int64
        public var set: Int64
        public var reps: Int64?
        public var kg: Double?
        public var seconds: Int64?
        public var notDone: Bool?

        public init(
            logId: String, step: Int64, set: Int64, reps: Int64? = nil, kg: Double? = nil, seconds: Int64? = nil,
            notDone: Bool? = nil
        ) {
            self.logId = logId
            self.step = step
            self.set = set
            self.reps = reps
            self.kg = kg
            self.seconds = seconds
            self.notDone = notDone
        }
    }

    public static let id = ActionID("session.fixSet")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("training.sessionLog"), .coach]
    public static let schema = Schema.object(
        properties: [
            ("logId", RecordRules.id), ("step", .integer(minimum: 0, maximum: 19)),
            ("set", .integer(minimum: 0, maximum: Int64(SetLog.maxPerLog - 1))),
            ("reps", .integer(minimum: 0, maximum: 500, refusal: .fits)),
            ("kg", .number(maximum: 1000, refusal: .fits)),
            ("seconds", .integer(minimum: 1, maximum: 3600, refusal: .fits)), ("notDone", .boolean),
        ], required: ["logId", "step", "set"])
    public static let codes: [RefusalCode] = [.shape, .fits, .gone, .locked]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        if let kg = i.kg, !(kg >= 0) { return [.fits] }
        if i.notDone != true && i.reps == nil && i.seconds == nil { return [.shape] }
        let (r, codes) = try await RecordRules.existing(.trainingSessions, i.logId, in: journal)
        if !codes.isEmpty { return codes }
        guard let r, r.sessionLog != nil, let fixed = fixed(r, i) else { return [.gone] }
        return JSON.encode(fixed).count > SessionLog.maxContentBytes ? [.fits] : []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        guard let old = try await RecordRules.existing(.trainingSessions, i.logId, in: journal).0,
            let content = fixed(old, i)
        else { throw UndoGone() }
        let write = try Writes.updateRecord(.trainingSessions, id: old.id, content: content, sealer: sealer)
        return Change(
            writes: [write], refs: [RecordRef(.trainingSessions, old.id)], undo: [.restoreRecord(old, exists: true)])
    }

    /// The stored content with its `results` put right; nil when the set to take out is not there. Only stored
    /// sets that read count towards `set`, as the reader skips the rest.
    static func fixed(_ r: SealedRecord, _ i: Input) -> JSONObject? {
        guard var content = r.opened else { return nil }
        var raw = content["results"]?.array ?? []
        let step = Int(i.step)
        let at = raw.indices.filter { SetLog.read(raw[$0])?.step == step }
        let set = Int(i.set)
        let fixed: SetLog? =
            i.notDone == true
            ? nil
            : SetLog(step: step, reps: i.reps.map(Int.init), kg: i.kg, seconds: i.seconds.map(Int.init))
        if set < at.count {
            if let fixed { raw[at[set]] = .object(fixed.json) } else { raw.remove(at: at[set]) }
        } else {
            guard let fixed else { return nil }
            let insert = at.last.map { $0 + 1 }
                ?? raw.indices.first { (SetLog.read(raw[$0])?.step ?? -1) > step } ?? raw.count
            raw.insert(.object(fixed.json), at: insert)
        }
        content["results"] = raw.isEmpty ? nil : .array(raw)
        return content
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        i.notDone == true ? "Took that set out." : "Corrected that set."
    }

    public static func words(_ code: RefusalCode) -> String? { SessionRecordRules.words(code) }
}

/// `session.deleteLog`. A ledger entry the log kept reads as owed again once its day is closed.
public enum SessionDeleteLog: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var logId: String
        public init(logId: String) { self.logId = logId }
    }

    public static let id = ActionID("session.deleteLog")
    public static let policy = ApplyPolicy.confirm(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("training.sessionLog"), .coach]
    public static let schema = Schema.object(properties: [("logId", RecordRules.id)], required: ["logId"])
    public static let codes: [RefusalCode] = [.shape, .gone]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        try await journal.record(.trainingSessions, id: i.logId) == nil ? [.gone] : []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        guard let old = try await journal.record(.trainingSessions, id: i.logId) else { throw UndoGone() }
        return Change(
            writes: [Writes.delete(.trainingSessions, id: old.id)], refs: [RecordRef(.trainingSessions, old.id)],
            undo: old.locked ? nil : [.restoreRecord(old, exists: false)])
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        let log = try await journal.record(.trainingSessions, id: i.logId)?.opened.flatMap { SessionLog.read(id: i.logId, $0) }
        return "Deleted \(log?.served?.spec.title ?? "that session")."
    }

    public static func words(_ code: RefusalCode) -> String? { SessionRecordRules.words(code) }
}
