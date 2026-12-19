import Foundation

// Day notes, urges, check-ins and moods: born sealed, so their content comes only from the opened envelope.
// Ported from lib/data/day_note.dart, urge.dart, check_in.dart and mood.dart.

func plain(_ document: StoredDocument, _ key: String) -> JSONValue? { document[key].map(BackupTags.encode) }

func isDayKey(_ s: String) -> Bool {
    let u = Array(s.utf8)
    return u.count == 10 && u[4] == 45 && u[7] == 45
        && [0, 1, 2, 3, 5, 6, 8, 9].allSatisfy { u[$0] >= 48 && u[$0] <= 57 }
}

func without(_ o: JSONObject, _ known: Set<String>) -> JSONObject {
    JSONObject(entries: o.filter { !known.contains($0.key) }.map { ($0.key, $0.value) })
}

/// A note about one local day (`dayNotes`).
public struct DayNote: Equatable, Sendable {
    static let keys: Set<String> = ["text", "triggers", "followUpQuestion", "followUpQuote", "followUpAnswer"]

    public var id: String
    public var ownerID: String
    /// As `yyyy-MM-dd`; empty when missing or malformed.
    public var day: String
    public var createdAt: Timestamp
    public var text: String
    public var triggers: [String]
    public var followUp: FollowUp?
    /// The envelope would not open here (or there is none): never written back.
    public var locked: Bool
    public var rest: JSONObject

    public init(id: String, document: StoredDocument, opened: JSONObject?) {
        let c = opened ?? JSONObject()
        self.id = id
        ownerID = Read.string(plain(document, "ownerID"))
        let d = plain(document, "day")?.string ?? ""
        day = isDayKey(d) ? d : ""
        createdAt = Read.timestamp(document["createdAt"])
        text = c["text"]?.string ?? ""
        triggers = Read.triggers(c["triggers"])
        followUp = FollowUp.read(c)
        locked = opened == nil
        rest = without(c, Self.keys)
    }

    public var content: JSONObject {
        var o = JSONObject(["text": .string(text), "triggers": .array(triggers.map(JSONValue.string))])
        if let followUp { for (k, v) in followUp.content { o[k] = v } }
        for (k, v) in rest { o[k] = v }
        return o
    }
}

public enum UrgeOutcome: String, Sendable { case passed, stillThere, hadOne }

public struct UrgeContent: Equatable, Sendable {
    static let keys: Set<String> = ["strength", "zone", "outcome", "outcomeAt"]

    public var strength: Int64?
    public var zone: String?
    /// Kept only together with `outcomeAtMs`.
    public var outcome: UrgeOutcome?
    public var outcomeAtMs: Int64?
    public var rest: JSONObject

    public init(_ c: JSONObject) {
        if case .int(let s)? = c["strength"], s >= Limits.minUrge, s <= Limits.maxUrge { strength = s } else { strength = nil }
        zone = Read.nonEmpty(c["zone"])
        let outcome: UrgeOutcome? = Read.named(c["outcome"])
        let at = c["outcomeAt"]?.int
        self.outcome = at == nil ? nil : outcome
        outcomeAtMs = outcome == nil ? nil : at
        rest = without(c, Self.keys)
    }

    public var content: JSONObject {
        var o = JSONObject(["strength": strength.map(JSONValue.int) ?? .null])
        if let zone { o["zone"] = .string(zone) }
        if let outcome, let outcomeAtMs {
            o["outcome"] = .string(outcome.rawValue)
            o["outcomeAt"] = .int(outcomeAtMs)
        }
        for (k, v) in rest { o[k] = v }
        return o
    }
}

/// An urge (`urges`).
public struct Urge: Equatable, Sendable {
    public var id: String
    public var ownerID: String
    public var viceID: String
    public var createdAt: Timestamp
    public var content: UrgeContent
    public var locked: Bool

    public init(id: String, document: StoredDocument, opened: JSONObject?) {
        self.id = id
        ownerID = Read.string(plain(document, "ownerID"))
        viceID = Read.string(plain(document, "viceID"))
        createdAt = Read.timestamp(document["createdAt"])
        content = UrgeContent(opened ?? JSONObject())
        locked = opened == nil
    }
}

public enum CheckInVia: String, Sendable { case notification, sheet }

/// A random check-in's answer (`checkIns`).
public struct CheckInContent: Equatable, Sendable {
    static let keys: Set<String> = ["strength", "promptedAt", "zone", "answeredVia"]

    /// 0 to 5.
    public var strength: Int64?
    public var promptedAtMs: Int64?
    public var zone: String?
    public var via: CheckInVia?
    public var rest: JSONObject

    public init(_ c: JSONObject) {
        if case .int(let s)? = c["strength"], s >= 0, s <= 5 { strength = s } else { strength = nil }
        promptedAtMs = c["promptedAt"]?.int
        zone = Read.nonEmpty(c["zone"])
        via = Read.named(c["answeredVia"])
        rest = without(c, Self.keys)
    }

    public var content: JSONObject {
        var o = JSONObject(["strength": strength.map(JSONValue.int) ?? .null])
        if let promptedAtMs { o["promptedAt"] = .int(promptedAtMs) }
        if let zone { o["zone"] = .string(zone) }
        if let via { o["answeredVia"] = .string(via.rawValue) }
        for (k, v) in rest { o[k] = v }
        return o
    }
}

// MARK: Moods

public enum MoodSpan: String, Sendable, CaseIterable { case now, today }
public enum MoodVia: String, Sendable, CaseIterable { case wheel, entrySheet, checkIn, coachAsked, sayItLater }
public enum MoodPromptKind: String, Sendable, CaseIterable { case entry, checkIn, coach }

enum MoodLimits {
    static let maxFeelings = 2
    static let maxAbout = 12
    static let maxIDLength = 60
    static let vocabularyVersion: Int64 = 1
}

/// A vocabulary id: non-empty, at most 60 UTF-16 units.
func moodID(_ v: JSONValue?) -> String? {
    guard let s = v?.string, !s.isEmpty, s.utf16.count <= MoodLimits.maxIDLength else { return nil }
    return s
}

func moodOdds(_ v: JSONValue?) -> Double? {
    guard let d = v?.number, d.isFinite, d > 0, d <= 1 else { return nil }
    return d
}

public struct MoodTouch: Equatable, Sendable {
    public var x: Double
    public var y: Double

    static func read(_ v: JSONValue?) -> MoodTouch? {
        guard let o = v?.object, let x = o["x"]?.number, let y = o["y"]?.number, x.isFinite, y.isFinite,
            abs(x) <= 2, abs(y) <= 2
        else { return nil }
        return MoodTouch(x: x, y: y)
    }

    static func round(_ v: Double) -> Double { (v * 1000).rounded() / 1000 }

    var content: JSONObject { JSONObject(["x": .double(Self.round(x)), "y": .double(Self.round(y))]) }
}

public struct MoodFeeling: Equatable, Sendable {
    static let keys: Set<String> = ["family", "strength", "word", "touch"]

    public var family: String
    public var strength: Int64?
    public var word: String?
    public var touch: MoodTouch?
    public var rest: JSONObject

    public init(family: String, strength: Int64? = nil, word: String? = nil, touch: MoodTouch? = nil, rest: JSONObject = JSONObject()) {
        self.family = family
        self.strength = strength
        self.word = word
        self.touch = touch
        self.rest = rest
    }

    static func read(_ v: JSONValue) -> MoodFeeling? {
        guard let o = v.object, let family = moodID(o["family"]) else { return nil }
        var strength: Int64?
        if case .int(let s)? = o["strength"], s >= 1, s <= 5 { strength = s }
        return MoodFeeling(
            family: family, strength: strength, word: moodID(o["word"]), touch: MoodTouch.read(o["touch"]),
            rest: without(o, keys))
    }

    var content: JSONObject {
        var o = rest
        o["family"] = .string(family)
        if let strength { o["strength"] = .int(strength) }
        if let word { o["word"] = .string(word) }
        if let touch { o["touch"] = .object(touch.content) }
        return o
    }
}

/// A mood record's sealed content: a log, or a prompt left unanswered. Nil when `kind` names neither.
public enum MoodContent: Equatable, Sendable {
    case log(MoodLog)
    case miss(MoodMiss)

    static let known: Set<String> = [
        "kind", "feelings", "cantSay", "span", "day", "about", "via", "prompted", "promptKind", "promptedAt", "odds",
        "activity", "vocab", "note", "zone",
    ]

    public static func read(_ c: JSONObject) -> MoodContent? {
        // Unknown keys, and an enum value this build cannot name, are kept as they were.
        let rest = JSONObject(
            entries: c.filter { e in
                if !known.contains(e.key) { return true }
                guard let s = e.value.string else { return false }
                switch e.key {
                case "span": return MoodSpan(rawValue: s) == nil
                case "via": return MoodVia(rawValue: s) == nil
                case "promptKind": return MoodPromptKind(rawValue: s) == nil
                default: return false
                }
            }.map { ($0.key, $0.value) })
        switch c["kind"] {
        case .string("unanswered")?: return .miss(MoodMiss(c, rest: rest))
        case .string("log")?, nil: return .log(MoodLog(c, rest: rest))
        default: return nil
        }
    }

    public var content: JSONObject {
        switch self {
        case .log(let l): l.content
        case .miss(let m): m.content
        }
    }
}

public struct MoodLog: Equatable, Sendable {
    public var feelings: [MoodFeeling]
    public var cantSay: Bool
    public var span: MoodSpan
    public var day: String?
    public var about: [String]
    public var via: MoodVia
    public var prompted: Bool
    public var promptKind: MoodPromptKind?
    public var promptedAtMs: Int64?
    public var odds: Double?
    public var activityID: String?
    public var vocab: Int64
    /// Feelings past the second, kept as they were.
    public var laterFeelings: [JSONValue]
    public var note: String?
    public var zone: String?
    public var rest: JSONObject

    init(_ c: JSONObject, rest: JSONObject) {
        let list = c["feelings"]?.array
        feelings = (list ?? []).prefix(MoodLimits.maxFeelings).compactMap(MoodFeeling.read)
        cantSay = c["cantSay"] == .bool(true)
        span = Read.named(c["span"]) ?? .now
        day = c["day"]?.string.flatMap { isDayKey($0) ? $0 : nil }
        about = (c["about"]?.array ?? []).prefix(MoodLimits.maxAbout).compactMap(moodID)
        via = Read.named(c["via"]) ?? .wheel
        prompted = c["prompted"] == .bool(true)
        promptKind = Read.named(c["promptKind"])
        promptedAtMs = c["promptedAt"]?.int
        odds = moodOdds(c["odds"])
        activityID = moodID(c["activity"])
        if case .int(let v)? = c["vocab"], v > 0 { vocab = v } else { vocab = MoodLimits.vocabularyVersion }
        laterFeelings = Array((list ?? []).dropFirst(MoodLimits.maxFeelings))
        if let n = c["note"]?.string, !n.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { note = n } else { note = nil }
        zone = Read.nonEmpty(c["zone"])
        self.rest = rest
    }

    public var content: JSONObject {
        var o = JSONObject(["kind": .string("log")])
        o["feelings"] = .array(cantSay ? [] : feelings.prefix(MoodLimits.maxFeelings).map { .object($0.content) } + laterFeelings)
        o["cantSay"] = .bool(cantSay)
        o["span"] = .string(span.rawValue)
        if let day { o["day"] = .string(day) }
        o["about"] = .array(about.prefix(MoodLimits.maxAbout).map(JSONValue.string))
        o["via"] = .string(via.rawValue)
        o["prompted"] = .bool(prompted)
        if let promptKind { o["promptKind"] = .string(promptKind.rawValue) }
        if let promptedAtMs { o["promptedAt"] = .int(promptedAtMs) }
        if let odds { o["odds"] = .double(odds) }
        if let activityID { o["activity"] = .string(activityID) }
        o["vocab"] = .int(vocab)
        if let note { o["note"] = .string(note) }
        if let zone { o["zone"] = .string(zone) }
        for (k, v) in rest { o[k] = v }
        return o
    }
}

public struct MoodMiss: Equatable, Sendable {
    public var promptKind: MoodPromptKind?
    public var promptedAtMs: Int64?
    public var odds: Double?
    public var zone: String?
    public var rest: JSONObject

    init(_ c: JSONObject, rest: JSONObject) {
        promptKind = Read.named(c["promptKind"])
        promptedAtMs = c["promptedAt"]?.int
        odds = moodOdds(c["odds"])
        zone = Read.nonEmpty(c["zone"])
        self.rest = rest
    }

    public var content: JSONObject {
        var o = JSONObject(["kind": .string("unanswered")])
        if let promptKind { o["promptKind"] = .string(promptKind.rawValue) }
        if let promptedAtMs { o["promptedAt"] = .int(promptedAtMs) }
        if let odds { o["odds"] = .double(odds) }
        if let zone { o["zone"] = .string(zone) }
        for (k, v) in rest { o[k] = v }
        return o
    }
}

/// A mood record (`moods`). Content is nil when the envelope will not open or names an unknown kind.
public struct Mood: Equatable, Sendable {
    public var id: String
    public var ownerID: String
    public var createdAt: Timestamp
    public var content: MoodContent?

    public init(id: String, document: StoredDocument, opened: JSONObject?) {
        self.id = id
        ownerID = Read.string(plain(document, "ownerID"))
        createdAt = Read.timestamp(document["createdAt"])
        content = opened.flatMap(MoodContent.read)
    }
}
