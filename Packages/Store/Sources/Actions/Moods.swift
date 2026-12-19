import Foundation
import Store

enum MoodRules {
    static let vocabID = Schema.string(minUTF16: 1, maxUTF16: 60, refusal: .unknownWord)
    static let about = Schema.array(items: vocabID, maxItems: 12)
    static let note = Schema.string(maxUTF16: TextBound.note.limit, refusal: .long)
    static let strength = Schema.integer(minimum: 1, maximum: 5)

    static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .unknownWord: "That feeling isn't one Penchant knows. Pick one from the wheel."
        case .long: "Keep the note to 500 characters or fewer."
        default: RecordRules.words(code, thing: "mood")
        }
    }

    /// The first feeling, as the wheel saves it; nil for "can't say".
    static func feeling(family: String?, word: String?, strength: Int64?) -> JSONValue? {
        guard let family else { return nil }
        var o = JSONObject(["family": .string(family)])
        if let strength { o["strength"] = .int(strength) }
        if let word { o["word"] = .string(word) }
        return .object(o)
    }

    static let also = Schema.object(
        properties: [("family", vocabID), ("word", vocabID), ("strength", strength)], required: ["family"])

    static func unknown(_ ids: [String?], ctx: ActionContext) -> Bool {
        ids.compactMap { $0 }.contains { !ctx.knownMoodID($0) }
    }
}

/// The second feeling of a mixed log ("+ Mixed"), stored as the second item of `feelings`.
public struct MoodAlso: Codable, Sendable, Equatable {
    public var family: String
    public var word: String?
    public var strength: Int64?
    public init(family: String, word: String? = nil, strength: Int64? = nil) {
        self.family = family
        self.word = word
        self.strength = strength
    }

    var ids: [String?] { [family, word] }
}

/// `mood.log`: one feeling from the wheel (a family, perhaps a word and a strength), or "can't say".
public enum MoodNew: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var family: String?
        public var word: String?
        public var strength: Int64?
        /// `now` (the default) or `today`, the day as a whole.
        public var span: String?
        public var about: [String]?
        public var note: String?
        /// The entry this mood was asked after.
        public var entryId: String?
        /// A `MoodVia` name; `wheel` when absent.
        public var via: String?
        /// Nil: now.
        public var at: Date?
        /// A second feeling; needs `family`.
        public var also: MoodAlso?

        public init(
            family: String? = nil, word: String? = nil, strength: Int64? = nil, span: MoodSpan = .now,
            about: [String]? = nil, note: String? = nil, entryId: String? = nil, via: MoodVia = .wheel, at: Date? = nil,
            also: MoodAlso? = nil
        ) {
            self.family = family
            self.word = word
            self.strength = strength
            self.span = span.rawValue
            self.about = about
            self.note = note
            self.entryId = entryId
            self.via = via.rawValue
            self.at = at
            self.also = also
        }
    }

    public static let id = ActionID("mood.log")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("log.mood"), .route("log.habit.mood"), .need("checkIn"), .coach]
    public static let schema = Schema.object(
        properties: [
            ("family", MoodRules.vocabID), ("word", MoodRules.vocabID), ("strength", MoodRules.strength),
            ("span", .string(values: MoodSpan.allCases.map(\.rawValue))), ("about", MoodRules.about),
            ("note", MoodRules.note), ("entryId", RecordRules.id),
            ("via", .string(values: MoodVia.allCases.map(\.rawValue))), ("at", RecordRules.at),
            ("also", MoodRules.also),
        ], required: [])
    public static let codes: [RefusalCode] = [.shape, .unknownWord, .future, .long]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        if i.family == nil && (i.word != nil || i.strength != nil || i.also != nil) { return [.shape] }
        if MoodRules.unknown([i.family, i.word] + (i.also?.ids ?? []) + (i.about ?? []), ctx: ctx) {
            return [.unknownWord]
        }
        if let at = i.at, at > ctx.now { return [.future] }
        return []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        let at = i.at ?? ctx.now
        let feeling = MoodRules.feeling(family: i.family, word: i.word, strength: i.strength)
        let second = feeling == nil ? nil : i.also.flatMap { MoodRules.feeling(family: $0.family, word: $0.word, strength: $0.strength) }
        var c = JSONObject([
            "kind": .string("log"), "feelings": .array([feeling, second].compactMap { $0 }), "cantSay": .bool(feeling == nil),
            "span": .string(i.span ?? MoodSpan.now.rawValue),
        ])
        if i.span == MoodSpan.today.rawValue { c["day"] = .string(ctx.day(of: at).text) }
        c["about"] = .array((i.about ?? []).map(JSONValue.string))
        c["via"] = .string(i.via ?? MoodVia.wheel.rawValue)
        c["prompted"] = .bool(false)
        c["vocab"] = .int(ctx.moodVocabulary)
        if let entry = i.entryId { c["activity"] = .string(entry) }
        if let note = i.note, !note.isEmpty { c["note"] = .string(note) }
        c["zone"] = .string(ctx.timeZone.identifier)
        // Through the reader, so what is sealed is exactly what every build reads back.
        guard let content = MoodContent.read(c)?.content else { throw WriteRefusal.badShape }
        let id = ctx.newID()
        let write = try Writes.createRecord(.moods, id: id, ownerID: ctx.person, createdAt: at, content: content, sealer: sealer)
        let ref = RecordRef(.moods, id)
        return Change(writes: [write], refs: [ref], undo: [.deleteRecord(ref)])
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        "Logged a mood" + Wording.when(i.at ?? ctx.now, ctx: ctx) + "."
    }

    public static func words(_ code: RefusalCode) -> String? { MoodRules.words(code) }
}

/// `mood.edit`: the feelings, the tags or the note of a mood already logged.
public enum MoodEdit: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var moodId: String
        public var family: String?
        public var word: Patch<String>
        public var strength: Patch<Int64>
        public var about: [String]?
        public var note: Patch<String>
        /// Sets or clears the second feeling; setting one needs a first.
        public var also: Patch<MoodAlso>

        public init(
            moodId: String, family: String? = nil, word: Patch<String> = .keep, strength: Patch<Int64> = .keep,
            about: [String]? = nil, note: Patch<String> = .keep, also: Patch<MoodAlso> = .keep
        ) {
            self.moodId = moodId
            self.family = family
            self.word = word
            self.strength = strength
            self.about = about
            self.note = note
            self.also = also
        }

        enum CodingKeys: String, CodingKey { case moodId, family, word, strength, about, note, also }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            moodId = try c.decode(String.self, forKey: .moodId)
            family = try c.decodeIfPresent(String.self, forKey: .family)
            word = try c.patch(.word)
            strength = try c.patch(.strength)
            about = try c.decodeIfPresent([String].self, forKey: .about)
            note = try c.patch(.note)
            also = try c.patch(.also)
        }

        public func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(moodId, forKey: .moodId)
            try c.encodeIfPresent(family, forKey: .family)
            try c.patch(word, .word)
            try c.patch(strength, .strength)
            try c.encodeIfPresent(about, forKey: .about)
            try c.patch(note, .note)
            try c.patch(also, .also)
        }
    }

    public static let id = ActionID("mood.edit")
    public static let policy = ApplyPolicy.confirm(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("mood.edit"), .coach]
    public static let schema = Schema.object(
        properties: [
            ("moodId", RecordRules.id), ("family", MoodRules.vocabID), ("word", .nullable(MoodRules.vocabID)),
            ("strength", .nullable(MoodRules.strength)), ("about", MoodRules.about), ("note", .nullable(MoodRules.note)),
            ("also", .nullable(MoodRules.also)),
        ], required: ["moodId"])
    public static let codes: [RefusalCode] = [.shape, .gone, .locked, .unknownWord, .long]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        let (r, codes) = try await RecordRules.existing(.moods, i.moodId, in: journal)
        if !codes.isEmpty { return codes }
        guard case .log(let log)? = r?.mood?.content else { return [.gone] }
        if case .set = i.also, i.family == nil, log.cantSay || log.feelings.isEmpty { return [.shape] }
        let ids = [i.family, i.word.value] + (i.also.value?.ids ?? []) + (i.about ?? [])
        return MoodRules.unknown(ids, ctx: ctx) ? [.unknownWord] : []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        guard let old = try await RecordRules.existing(.moods, i.moodId, in: journal).0,
            case .log(var log)? = old.mood?.content
        else { throw UndoGone() }
        var first = log.feelings.first
        if let family = i.family, first?.family != family {
            // A new family leaves the old one's word and touch behind.
            first = MoodFeeling(family: family, strength: first?.strength)
            log.cantSay = false
        }
        if var feeling = first {
            feeling.word = i.word.applied(to: feeling.word)
            feeling.strength = i.strength.applied(to: feeling.strength)
            switch i.also {
            case .keep:
                log.feelings = [feeling] + log.feelings.dropFirst()
            case .clear:
                log.feelings = [feeling]
                log.laterFeelings = []
            case .set(let a):
                // The same family keeps the touch and the keys a later build stored on it.
                var second = log.feelings.dropFirst().first.flatMap { $0.family == a.family ? $0 : nil }
                    ?? MoodFeeling(family: a.family)
                second.word = a.word
                second.strength = a.strength
                log.feelings = [feeling, second]
                log.laterFeelings = []
            }
        }
        if let about = i.about { log.about = about }
        log.note = i.note.applied(to: log.note)
        let write = try Writes.updateRecord(.moods, id: old.id, content: log.content, sealer: sealer)
        return Change(writes: [write], refs: [RecordRef(.moods, old.id)], undo: [.restoreRecord(old, exists: true)])
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        "Changed that mood."
    }

    public static func words(_ code: RefusalCode) -> String? { MoodRules.words(code) }
}

/// `mood.delete`.
public enum MoodDelete: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var moodId: String
        public init(moodId: String) { self.moodId = moodId }
    }

    public static let id = ActionID("mood.delete")
    public static let policy = ApplyPolicy.confirm(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("mood.edit"), .coach]
    public static let schema = Schema.object(properties: [("moodId", RecordRules.id)], required: ["moodId"])
    public static let codes: [RefusalCode] = [.shape, .gone]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        try await journal.record(.moods, id: i.moodId) == nil ? [.gone] : []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        guard let old = try await journal.record(.moods, id: i.moodId) else { throw UndoGone() }
        return Change(
            writes: [Writes.delete(.moods, id: old.id)], refs: [RecordRef(.moods, old.id)],
            undo: old.locked ? nil : [.restoreRecord(old, exists: false)])
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        "Deleted that mood."
    }

    public static func words(_ code: RefusalCode) -> String? { MoodRules.words(code) }
}
