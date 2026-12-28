import Foundation
import Store

enum EntryRules {
    static let tags = Schema.array(
        items: .string(minUTF16: 1, maxUTF16: TextBound.trigger.limit, refusal: .long), maxItems: 10, refusal: .tooManyTags)
    /// One line, as the Flutter app's `noteError`.
    static let note = Schema.string(maxUTF16: TextBound.note.limit, pattern: "^[^\\r\\n]*$", refusal: .long)
    static let urge = Schema.integer(minimum: Limits.minUrge, maximum: Limits.maxUrge)
    /// The largest whole number a stored measure can carry exactly.
    static let quantity = Schema.number(exclusiveMinimum: 0, maximum: 9_007_199_254_740_991, refusal: .amount)
    static let at = Schema.string(format: "date-time")
    /// The entry's own strength, overriding its habit's, as the frozen app's `ActivityContent.abv` and `caffeineMg`.
    static let abv = Schema.number(exclusiveMinimum: 0, maximum: Limits.maxAbv, refusal: .strength)
    static let caffeineMg = Schema.number(exclusiveMinimum: 0, maximum: Limits.maxCaffeineMg, refusal: .strength)

    /// A whole number is stored as `quantity` alone, the shape every build reads; anything finer as `amount` too.
    static func measure(_ x: Double) -> Measure {
        x.rounded() == x && x < 9_007_199_254_740_992 ? .whole(Int(x)) : .fine(x)
    }

    static func ms(_ d: Date) -> Int64 { Int64((d.timeIntervalSince1970 * 1000).rounded(.down)) }

    static let sharedWords: [RefusalCode: String] = [
        .shape: "That entry didn't come through whole. Try it again.",
        .unknownHabit: "There's no habit like that to log. Add it first.",
        .archived: "That habit is archived. Bring it back to log it.",
        .locked: "That can't be opened on this phone yet, so it can't be changed here. Enter your recovery key first.",
        .future: "That time hasn't happened yet. Pick a time up to now.",
        .amount: "Log an amount above 0.",
        .changed: "That entry changed since. Look at it again.",
        .tooManyTags: "Pick 10 tags or fewer.",
        .long: "Keep the note to one line of 500 characters or fewer, and each tag to 60.",
        .gone: "That entry isn't there any more.",
        .strength: "That strength is out of range: ABV above 0 and up to 100%, caffeine above 0 and up to 2,000 mg.",
    ]
}

// MARK: entry.log

public enum EntryLog: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var habitId: String
        public var quantity: Double
        /// Nil: now.
        public var at: Date?
        public var tags: [String]?
        public var note: String?
        public var urge: Int64?
        public var abv: Double?
        public var caffeineMg: Double?

        public init(
            habitId: String, quantity: Double, at: Date? = nil, tags: [String]? = nil, note: String? = nil,
            urge: Int64? = nil, abv: Double? = nil, caffeineMg: Double? = nil
        ) {
            self.habitId = habitId
            self.quantity = quantity
            self.at = at
            self.tags = tags
            self.note = note
            self.urge = urge
            self.abv = abv
            self.caffeineMg = caffeineMg
        }
    }

    public static let id = ActionID("entry.log")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [
        .route("log.chooser"), .route("today.habitRow"), .widget, .intent, .watch, .coach,
    ]
    public static let schema = Schema.object(
        properties: [
            ("habitId", HabitRules.idSchema), ("quantity", EntryRules.quantity), ("at", EntryRules.at),
            ("tags", EntryRules.tags), ("note", EntryRules.note), ("urge", EntryRules.urge),
            ("abv", EntryRules.abv), ("caffeineMg", EntryRules.caffeineMg),
        ], required: ["habitId", "quantity"])
    public static let codes: [RefusalCode] = [
        .shape, .unknownHabit, .archived, .locked, .future, .amount, .tooManyTags, .long, .strength,
    ]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        guard ctx.via != .food else { return [.shape] }
        guard let h = try await journal.habit(id: i.habitId) else { return [.unknownHabit] }
        var codes: [RefusalCode] = []
        if h.archived { codes.append(.archived) }
        if h.locked { codes.append(.locked) }
        if let at = i.at, at > ctx.now { codes.append(.future) }
        return codes
    }

    public static func needsConfirm(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> Bool {
        ctx.farAboveUsual(i.habitId, i.quantity)
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        var content = EntryContent(JSONObject(), keepRest: false)
        content.triggers = i.tags ?? []
        content.note = i.note.flatMap { $0.isEmpty ? nil : $0 }
        content.urge = i.urge
        content.abv = i.abv
        content.caffeineMg = i.caffeineMg
        content.writtenAtMs = EntryRules.ms(ctx.now)
        content.loggedVia = ctx.via
        content.zone = ctx.timeZone.identifier
        let entry = Entry(
            id: ctx.newID(), viceID: i.habitId, measure: EntryRules.measure(i.quantity).stored(), ownerID: ctx.person,
            createdAt: Timestamp(date: i.at ?? ctx.now), content: content)
        var desk = EventDesk(ctx: ctx, habits: try await journal.habits())
        desk.tap(entry, usual(i, ctx))
        return try desk.change(sealer)
    }

    /// What goes with a tap of the habit. The coach's entry is whole as it is told; one made outside the app, or filled in
    /// for an earlier day, may be older than the usual.
    static func usual(_ i: Input, _ ctx: ActionContext) -> (usual: CoachState.Usual, food: CoachState.Food)? {
        guard ctx.via != .coach, let goes = ctx.events?.state.usual(of: i.habitId) else { return nil }
        if [.widget, .watch, .caughtUp].contains(ctx.via), !TapFinish.isDue(i.at ?? ctx.now, goes.usual, now: ctx.now) { return nil }
        return goes
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        let h = try await journal.habit(id: i.habitId)
        let at = i.at.flatMap { abs($0.timeIntervalSince(ctx.now)) < 60 ? nil : $0 }
        return "Logged \(Wording.logged(i.quantity, of: h, ctx: ctx))" + (at.map { Wording.when($0, ctx: ctx) } ?? "") + "."
    }

    public static func words(_ code: RefusalCode) -> String? { EntryRules.sharedWords[code] }
}

// MARK: entry.edit

public enum EntryEdit: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var entryId: String
        public var quantity: Double?
        public var at: Date?
        /// The entry's own strength; `.clear` falls back to the habit's.
        public var abv: Patch<Double>
        public var caffeineMg: Patch<Double>

        public init(
            entryId: String, quantity: Double? = nil, at: Date? = nil, abv: Patch<Double> = .keep,
            caffeineMg: Patch<Double> = .keep
        ) {
            self.entryId = entryId
            self.quantity = quantity
            self.at = at
            self.abv = abv
            self.caffeineMg = caffeineMg
        }

        var changesStrength: Bool { abv != .keep || caffeineMg != .keep }

        enum CodingKeys: String, CodingKey { case entryId, quantity, at, abv, caffeineMg }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            entryId = try c.decode(String.self, forKey: .entryId)
            quantity = try c.decodeIfPresent(Double.self, forKey: .quantity)
            at = try c.decodeIfPresent(Date.self, forKey: .at)
            abv = try c.patch(.abv)
            caffeineMg = try c.patch(.caffeineMg)
        }

        public func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(entryId, forKey: .entryId)
            try c.encodeIfPresent(quantity, forKey: .quantity)
            try c.encodeIfPresent(at, forKey: .at)
            try c.patch(abv, .abv)
            try c.patch(caffeineMg, .caffeineMg)
        }
    }

    public static let id = ActionID("entry.edit")
    public static let policy = ApplyPolicy.confirm(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("entry"), .coach]
    public static let schema = Schema.object(
        properties: [
            ("entryId", HabitRules.idSchema), ("quantity", EntryRules.quantity), ("at", EntryRules.at),
            ("abv", .nullable(EntryRules.abv)), ("caffeineMg", .nullable(EntryRules.caffeineMg)),
        ],
        required: ["entryId"])
    public static let codes: [RefusalCode] = [.shape, .gone, .future, .amount, .locked, .strength]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        guard let e = try await journal.entry(id: i.entryId) else { return [.gone] }
        if let at = i.at, at > ctx.now { return [.future] }
        if i.changesStrength && e.locked { return [.locked] }
        return []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        guard let old = try await journal.entry(id: i.entryId) else { throw UndoGone() }
        // The quantity and time are plaintext, so a locked entry can still be edited; its envelope is untouched.
        let measure = i.quantity.map { EntryRules.measure($0).stored(keepAmount: old.amount != nil) }
        var content: EntryContent?
        if i.changesStrength {
            var c = old.content
            c.abv = i.abv.applied(to: c.abv)
            c.caffeineMg = i.caffeineMg.applied(to: c.caffeineMg)
            content = c
        }
        let write = try Writes.updateEntry(id: old.id, measure: measure, createdAt: i.at, content: content, sealer: sealer)
        var change = Change(
            writes: [write], refs: [RecordRef(.activities, old.id)],
            undo: [.restoreEntry(previous: old, measure: i.quantity != nil, time: i.at != nil, content: content != nil)])
        guard !old.locked, i.quantity != nil || i.at != nil else { return change }
        var now = i.quantity.map { EventDesk.counting(old, $0) } ?? old
        if let at = i.at { now.createdAt = Timestamp(date: at) }
        if let content { now.content = content }
        var desk = try await EventDesk(journal, ctx: ctx, entries: [old.id])
        desk.editEntry(now)
        change.add(try desk.change(sealer, except: old.id))
        return change
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        guard let e = try await journal.entry(id: i.entryId) else { return "Changed the entry." }
        let h = try await journal.habit(id: e.viceID)
        let now = i.quantity ?? Measure(quantity: Int(e.quantity), amount: e.amount).value
        return "Changed \(Wording.name(h)) to \(Wording.amount(now, of: h, ctx: ctx))"
            + Wording.when(i.at ?? e.createdAt.date, ctx: ctx) + "."
    }

    public static func words(_ code: RefusalCode) -> String? { EntryRules.sharedWords[code] }
}

// MARK: entry.delete

public enum EntryDelete: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var entryId: String
        public init(entryId: String) { self.entryId = entryId }
    }

    public static let id = ActionID("entry.delete")
    public static let policy = ApplyPolicy.confirm(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("entry.delete"), .coach]
    public static let schema = Schema.object(properties: [("entryId", HabitRules.idSchema)], required: ["entryId"])
    public static let codes: [RefusalCode] = [.shape, .gone]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        try await journal.entry(id: i.entryId) == nil ? [.gone] : []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        guard let old = try await journal.entry(id: i.entryId) else { throw UndoGone() }
        // A locked entry's content is unknown here, so it cannot be made again: no undo.
        var change = Change(
            writes: [Writes.delete(.activities, id: old.id)], refs: [RecordRef(.activities, old.id)],
            undo: old.locked ? nil : [.recreateEntry(old)])
        var desk = try await EventDesk(journal, ctx: ctx, entries: [old.id])
        desk.removeEntry(old.id)
        change.add(try desk.change(sealer, except: old.id))
        return change
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        guard let e = try await journal.entry(id: i.entryId) else { return "Deleted the entry." }
        let h = try await journal.habit(id: e.viceID)
        let amount = Measure(quantity: Int(e.quantity), amount: e.amount).value
        return "Deleted \(Wording.logged(amount, of: h, ctx: ctx))"
            + Wording.when(e.createdAt.date, ctx: ctx) + "."
    }

    public static func words(_ code: RefusalCode) -> String? { EntryRules.sharedWords[code] }
}

// MARK: entry.setContext ("What was going on?")

public enum EntrySetContext: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var entryId: String
        /// Replaces the entry's tags when present; `[]` is "Nothing to add".
        public var tags: [String]?
        public var note: String?
        public var urge: Patch<Int64> = .keep

        public init(entryId: String, tags: [String]? = nil, note: String? = nil, urge: Patch<Int64> = .keep) {
            self.entryId = entryId
            self.tags = tags
            self.note = note
            self.urge = urge
        }

        enum CodingKeys: String, CodingKey { case entryId, tags, note, urge }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            entryId = try c.decode(String.self, forKey: .entryId)
            tags = try c.decodeIfPresent([String].self, forKey: .tags)
            note = try c.decodeIfPresent(String.self, forKey: .note)
            urge = try c.patch(.urge)
        }

        public func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(entryId, forKey: .entryId)
            try c.encodeIfPresent(tags, forKey: .tags)
            try c.encodeIfPresent(note, forKey: .note)
            try c.patch(urge, .urge)
        }
    }

    public static let id = ActionID("entry.setContext")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("log.whatWasGoingOn"), .widget, .coach]
    public static let schema = Schema.object(
        properties: [
            ("entryId", HabitRules.idSchema), ("tags", EntryRules.tags), ("note", EntryRules.note),
            ("urge", .nullable(EntryRules.urge)),
        ], required: ["entryId"])
    public static let codes: [RefusalCode] = [.shape, .gone, .locked, .tooManyTags, .long]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        guard let e = try await journal.entry(id: i.entryId) else { return [.gone] }
        return e.locked ? [.locked] : []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        guard let old = try await journal.entry(id: i.entryId) else { throw UndoGone() }
        // The whole envelope is rewritten, so start from what it holds: keys this build does not know survive.
        var content = old.content
        if let tags = i.tags { content.triggers = tags }
        if let note = i.note { content.note = note.isEmpty ? nil : note }
        content.urge = i.urge.applied(to: content.urge)
        let write = try Writes.updateEntry(id: old.id, content: content, sealer: sealer)
        return Change(
            writes: [write], refs: [RecordRef(.activities, old.id)], undo: [.restoreEntry(previous: old, measure: false, time: false, content: true)])
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        guard let tags = i.tags else { return "Saved what was going on." }
        return tags.isEmpty ? "Saved: nothing to add." : "Saved: \(tags.joined(separator: ", "))."
    }

    public static func words(_ code: RefusalCode) -> String? { EntryRules.sharedWords[code] }
}
