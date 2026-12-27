import Foundation
import Store

/// `weight.log`: a weight as entered, in kg or lb; stored in kg.
public enum WeightLog: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var value: Double
        /// `kg` or `lb`.
        public var unit: String
        public var waistCm: Double?
        public var neckCm: Double?
        public var hipsCm: Double?
        /// Nil: now.
        public var at: Date?
        public init(
            value: Double, unit: MassUnits, waistCm: Double? = nil, neckCm: Double? = nil, hipsCm: Double? = nil,
            at: Date? = nil
        ) {
            self.value = value
            self.unit = unit == .pounds ? "lb" : "kg"
            self.waistCm = waistCm
            self.neckCm = neckCm
            self.hipsCm = hipsCm
            self.at = at
        }
    }

    static let kgPerPound = 0.45359237
    static let tape = Schema.number(exclusiveMinimum: 0, maximum: 250, refusal: .amount)

    public static let id = ActionID("weight.log")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("log.weight"), .need("weighIn"), .coach]
    public static let schema = Schema.object(
        properties: [
            ("value", .number(exclusiveMinimum: 0, maximum: 900, refusal: .amount)),
            ("unit", .string(values: ["kg", "lb"])), ("waistCm", tape), ("neckCm", tape), ("hipsCm", tape),
            ("at", RecordRules.at),
        ], required: ["value", "unit"])
    public static let codes: [RefusalCode] = [.shape, .amount, .future]

    static func kg(_ i: Input) -> Double { ((i.unit == "lb" ? i.value * kgPerPound : i.value) * 100).rounded() / 100 }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        if let at = i.at, at > ctx.now { return [.future] }
        // What every build's reader accepts (`WeighIn.read`).
        return (20...400).contains(kg(i)) ? [] : [.amount]
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        var c = JSONObject(["v": .int(1), "at": .int(RecordRules.ms(i.at ?? ctx.now)), "kg": .double(kg(i))])
        if let v = i.waistCm { c["waistCm"] = .double(v) }
        if let v = i.neckCm { c["neckCm"] = .double(v) }
        if let v = i.hipsCm { c["hipsCm"] = .double(v) }
        c["via"] = .string(ctx.via == .coach ? WeighInVia.coach.rawValue : WeighInVia.sheet.rawValue)
        guard let content = WeighIn.read(c)?.json else { throw WriteRefusal.badShape }
        let id = ctx.newID()
        let write = try Writes.createRecord(
            .weighIns, id: id, ownerID: ctx.person, createdAt: ctx.now, content: content, sealer: sealer)
        let ref = RecordRef(.weighIns, id)
        return Change(writes: [write], refs: [ref], undo: [.deleteRecord(ref)])
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        "Logged \(Wording.number(i.value, ctx: ctx)) \(i.unit)" + Wording.when(i.at ?? ctx.now, ctx: ctx) + "."
    }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .amount: "Log a weight between 20 and 400 kg."
        default: RecordRules.words(code, thing: "weight")
        }
    }
}

/// `weight.fix`: a weigh-in's weight, its tape measures and when it was taken, as its page holds them. How it was made
/// and any key a later build wrote stay as stored.
public enum WeightFix: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var weighInId: String
        /// Nil keeps the weight stored.
        public var value: Double?
        public var unit: String
        /// Nil: not measured.
        public var waistCm: Double?
        public var neckCm: Double?
        public var hipsCm: Double?
        public var at: Date
        public init(
            weighInId: String, value: Double? = nil, unit: MassUnits, waistCm: Double? = nil, neckCm: Double? = nil,
            hipsCm: Double? = nil, at: Date
        ) {
            self.weighInId = weighInId
            self.value = value
            self.unit = unit == .pounds ? "lb" : "kg"
            self.waistCm = waistCm
            self.neckCm = neckCm
            self.hipsCm = hipsCm
            self.at = at
        }
    }

    public static let id = ActionID("weight.fix")
    public static let policy = ApplyPolicy.uiOnly
    public static let entryPoints: [EntryPoint] = [.route("food.weight")]
    public static let schema = Schema.object(
        properties: [
            ("weighInId", RecordRules.id), ("value", .number(exclusiveMinimum: 0, maximum: 900, refusal: .amount)),
            ("unit", .string(values: ["kg", "lb"])), ("waistCm", WeightLog.tape), ("neckCm", WeightLog.tape),
            ("hipsCm", WeightLog.tape), ("at", RecordRules.at),
        ], required: ["weighInId", "unit", "at"])
    public static let codes: [RefusalCode] = [.shape, .amount, .future, .gone, .locked]

    static func content(_ i: Input, _ old: JSONObject) -> JSONObject {
        var o = old
        if let value = i.value { o["kg"] = .double(WeightLog.kg(.init(value: value, unit: i.unit == "lb" ? .pounds : .kilograms))) }
        o["at"] = .int(RecordRules.ms(i.at))
        for (key, cm) in [("waistCm", i.waistCm), ("neckCm", i.neckCm), ("hipsCm", i.hipsCm)] { o[key] = cm.map(JSONValue.double) }
        return o
    }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        let (r, codes) = try await RecordRules.existing(.weighIns, i.weighInId, in: journal)
        guard let old = r?.opened else { return codes.isEmpty ? [.locked] : codes }
        if i.at > ctx.now { return [.future] }
        guard let next = WeighIn.read(content(i, old)) else { return [.amount] }
        // A measure outside a tape's bounds reads as not measured.
        let kept = (next.waistCm != nil) == (i.waistCm != nil) && (next.neckCm != nil) == (i.neckCm != nil) && (next.hipsCm != nil) == (i.hipsCm != nil)
        return kept ? [] : [.amount]
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        guard let old = try await journal.record(.weighIns, id: i.weighInId), let stored = old.opened else { throw UndoGone() }
        return Change(
            writes: [try Writes.updateRecord(.weighIns, id: old.id, content: content(i, stored), sealer: sealer)],
            refs: [RecordRef(.weighIns, old.id)], undo: [.restoreRecord(old, exists: true)],
            undoUntil: ctx.now.addingTimeInterval(ApplyPolicy.week))
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String { "Weigh-in changed." }

    public static func words(_ code: RefusalCode) -> String? {
        code == .gone || code == .locked ? RecordRules.words(code, thing: "weigh-in") : WeightLog.words(code)
    }
}

/// `weight.delete`: one weigh-in.
public enum WeightDelete: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var weighInId: String
        public init(weighInId: String) { self.weighInId = weighInId }
    }

    public static let id = ActionID("weight.delete")
    public static let policy = ApplyPolicy.uiOnly
    public static let entryPoints: [EntryPoint] = [.route("food.weight")]
    public static let schema = Schema.object(properties: [("weighInId", RecordRules.id)], required: ["weighInId"])
    public static let codes: [RefusalCode] = [.shape, .gone]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        try await journal.record(.weighIns, id: i.weighInId) == nil ? [.gone] : []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        guard let old = try await journal.record(.weighIns, id: i.weighInId) else { throw UndoGone() }
        return Change(
            writes: [Writes.delete(.weighIns, id: old.id)], refs: [RecordRef(.weighIns, old.id)],
            undo: old.locked ? nil : [.restoreRecord(old, exists: false)], undoUntil: ctx.now.addingTimeInterval(ApplyPolicy.week))
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String { "Weigh-in deleted." }

    public static func words(_ code: RefusalCode) -> String? { RecordRules.words(code, thing: "weigh-in") }
}

/// `session.logWithoutPlayer` for a workout outside the plan: a type, a start and minutes, perhaps a distance and
/// an effort. A done session log keyed `outside-…` whose served snapshot holds the type (`outside-run`, its title)
/// and the minutes, so the Flutter app reads and rewrites it without loss; only `distanceM` sits beside the known
/// fields, and the Flutter app drops it the first time it rewrites the log (a heart rate found, a next-day answer).
public enum WorkoutLog: Action {
    public struct Input: Codable, Sendable, Equatable {
        /// A workout type's id, such as `run`, `walk`, `ride`, `swim`, `strength`, `other`.
        public var kind: String
        public var start: Date
        public var minutes: Int64
        public var distanceM: Double?
        /// Borg 6 to 20.
        public var effort: Int64?
        public init(kind: String, start: Date, minutes: Int64, distanceM: Double? = nil, effort: Int64? = nil) {
            self.kind = kind
            self.start = start
            self.minutes = minutes
            self.distanceM = distanceM
            self.effort = effort
        }
    }

    public static let id = ActionID("session.logWithoutPlayer")
    public static let policy = ApplyPolicy.confirm(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("log.workout"), .coach]
    public static let schema = Schema.object(
        properties: [
            ("kind", .string(minUTF16: 1, maxUTF16: 40, pattern: "^[a-z][a-zA-Z0-9-]*$")),
            ("start", RecordRules.at), ("minutes", .integer(minimum: 1, maximum: 1440, refusal: .amount)),
            ("distanceM", .number(exclusiveMinimum: 0, maximum: 1_000_000, refusal: .amount)),
            ("effort", .integer(minimum: SessionLog.minEffort, maximum: SessionLog.maxEffort, refusal: .amount)),
        ], required: ["kind", "start", "minutes"])
    public static let codes: [RefusalCode] = [.shape, .amount, .future]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        i.start > ctx.now ? [.future] : []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        let id = ctx.newID()
        let kind = kinds.contains(i.kind.lowercased()) ? i.kind.lowercased() : "other"
        // The Flutter reader: a snapshot's minutes 0 to 600, a step's variant id lowercase, seconds 10 to 14400.
        let seconds = i.minutes * 60
        let step = StepSpec(variant: "outside-\(kind)", seconds: seconds <= 14_400 ? Int(seconds) : nil)
        let spec = SessionSpec(kind: sessionKind(kind), title: title(kind), groups: [GroupSpec(steps: [step])])
        let log = SessionLog(
            id: id, sessionKey: "outside-\(id)", plannedFor: ctx.day(of: i.start).text, outcome: .done,
            loggedAtMs: RecordRules.ms(ctx.now), effort: i.effort.map(Int.init), zone: ctx.timeZone.identifier,
            served: SessionSnapshot(key: "outside-\(kind)", spec: spec, minutes: Int(min(i.minutes, 600))),
            startedAtMs: RecordRules.ms(i.start))
        var content = log.json
        if let d = i.distanceM { content["distanceM"] = .double(d) }
        let write = try Writes.createRecord(
            .trainingSessions, id: id, ownerID: ctx.person, createdAt: ctx.now, content: content, sealer: sealer)
        let ref = RecordRef(.trainingSessions, id)
        return Change(writes: [write], refs: [ref], undo: [.deleteRecord(ref)])
    }

    /// The types a log keeps; any other id the coach sends logs as `other`.
    public static let kinds = ["run", "walk", "ride", "swim", "strength", "other"]

    public static func title(_ kind: String) -> String {
        switch kind {
        case "run": "Run"
        case "walk": "Walk"
        case "ride": "Ride"
        case "swim": "Swim"
        case "strength": "Strength"
        default: "Workout"
        }
    }

    public static func noun(_ kind: String) -> String {
        switch kind {
        case "strength": "strength session"
        case "run", "walk", "ride", "swim": kind
        default: "workout"
        }
    }

    static func sessionKind(_ kind: String) -> SessionKind {
        switch kind {
        case "walk": .walk
        case "strength": .strength
        default: .easy
        }
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        "Logged a \(i.minutes)-minute \(noun(i.kind.lowercased()))" + Wording.when(i.start, ctx: ctx) + "."
    }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .amount: "Log between 1 minute and 24 hours, and an effort from 6 to 20."
        default: RecordRules.words(code, thing: "workout")
        }
    }
}
