import Foundation

// `coachMessages`, ported from lib/train/coach/messages.dart. Field envelope under the journal key.

public enum MessageRole: String, Sendable { case person, coach, event }

public enum CoachTrigger: String, Sendable {
    case message, afterSession, weekStart, verdictDue, quiet, checkIn, intakeDone, retry, breach
}

public enum Grade: String, CaseIterable, Sendable {
    case a = "A", b = "B", c = "C", d = "D", f = "F"
}

public enum Medals {
    /// `medalRules`' ids; one ending `-` is a prefix that needs more after it.
    static let ids = [
        "first-session", "first-full-week", "streak-4", "streak-12", "streak-26", "streak-52", "sessions-10",
        "sessions-50", "sessions-100", "hours-10", "hours-25", "hours-50", "hours-100", "km-50", "km-100", "km-250",
        "km-500", "block-", "pb-", "made-good",
    ]

    public static func known(_ id: String) -> Bool {
        guard id.wholeMatch(of: /[a-z][a-z0-9-]{1,50}/) != nil else { return false }
        return ids.contains { $0.hasSuffix("-") ? id.hasPrefix($0) && id.count > $0.count : $0 == id }
    }
}

public struct MatchedEntry: Equatable, Sendable {
    public var entry: String
    public var habit: String
    public var atMs: Int64

    static func read(_ v: JSONValue) -> MatchedEntry? {
        let m = CoachRead.map(v)
        guard let entry = CoachRead.text(m["entry"], 200), let habit = CoachRead.text(m["habit"], 128),
            let at = CoachRead.instant(m["at"])
        else { return nil }
        return MatchedEntry(entry: entry, habit: habit, atMs: at)
    }

    var json: JSONObject { JSONObject(["entry": .string(entry), "habit": .string(habit), "at": .int(atMs)]) }
}

public struct ActionOutcome: Equatable, Sendable {
    public var type: String
    public var applied: Bool
    public var reason, summary, undo, link, what, was, now: String?
    public var day: String?
    public var meal: String?
    public var est: Bool
    public var matched: [MatchedEntry]

    static func read(_ v: JSONValue) -> ActionOutcome? {
        let m = CoachRead.map(v)
        guard let type = CoachRead.text(m["type"], 40), let applied = m["applied"]?.bool else { return nil }
        return ActionOutcome(
            type: type, applied: applied, reason: CoachRead.text(m["reason"], 40), summary: CoachRead.text(m["summary"], 160),
            undo: CoachRead.text(m["undo"], 8), link: CoachRead.text(m["link"], 500), what: CoachRead.text(m["what"], 80),
            was: CoachRead.text(m["was"], 60), now: CoachRead.text(m["now"], 60), day: CoachRead.day(m["day"]),
            meal: CoachRead.text(m["meal"], 40), est: m["est"] == .bool(true),
            matched: CoachRead.listOf(m["matched"], max: 12, MatchedEntry.read))
    }

    var json: JSONObject {
        var o = JSONObject(["type": .string(type), "applied": .bool(applied)])
        for (k, v) in [("reason", reason), ("summary", summary), ("undo", undo), ("link", link), ("what", what), ("was", was),
            ("now", now), ("day", day), ("meal", meal)]
        {
            if let v { o[k] = .string(v) }
        }
        if est { o["est"] = .bool(true) }
        if !matched.isEmpty { o["matched"] = .array(matched.map { .object($0.json) }) }
        return o
    }
}

public struct CoachMessage: Equatable, Sendable {
    static let keys: Set<String> = [
        "v", "role", "at", "text", "trigger", "outcomes", "verdictWeek", "verdictGrade", "commendation", "medal", "undid",
        "cost", "photos",
    ]
    public static let maxPersonMessage = 1000

    public var role: MessageRole
    public var atMs: Int64
    public var text: String?
    public var trigger: CoachTrigger?
    public var outcomes: [ActionOutcome]
    public var verdictWeek: String?
    public var verdictGrade: Grade?
    public var commendation: String?
    public var medal: String?
    public var undid: String?
    public var cost: Double?
    public var photos: [String]
    /// Keys this build does not know, kept on reseal.
    public var rest: JSONObject

    /// `CoachMessage.fromJson`: nil without a role and time, or a person's or coach's message with no text or photo.
    public static func read(_ v: JSONValue) -> CoachMessage? {
        let m = CoachRead.map(v)
        guard let role: MessageRole = CoachRead.named(m["role"]), let at = CoachRead.instant(m["at"]) else { return nil }
        let text = CoachRead.text(m["text"], role == .person ? maxPersonMessage : 4000, allowNewlines: true)
        let photos = role == .person ? CoachRead.listOf(m["photos"], max: 6) { CoachRead.text($0, 128) } : []
        if role != .event && text == nil && photos.isEmpty { return nil }
        let cost = m["cost"]?.number.flatMap { $0.isFinite && $0 >= 0 && $0 < 100 ? $0 : nil }
        return CoachMessage(
            role: role, atMs: at, text: text, trigger: CoachRead.named(m["trigger"]),
            outcomes: CoachRead.listOf(m["outcomes"], max: 24, ActionOutcome.read), verdictWeek: CoachRead.day(m["verdictWeek"]),
            verdictGrade: CoachRead.named(m["verdictGrade"]), commendation: CoachRead.text(m["commendation"], 60),
            medal: m["medal"]?.string.flatMap { Medals.known($0) ? $0 : nil }, undid: CoachRead.text(m["undid"], 8),
            cost: cost, photos: photos, rest: unknownKeys(m, keys))
    }

    /// The Flutter `toJson`'s keys and order.
    public var json: JSONObject {
        var o = JSONObject(["v": .int(1), "role": .string(role.rawValue), "at": .int(atMs)])
        if let text { o["text"] = .string(text) }
        if let trigger { o["trigger"] = .string(trigger.rawValue) }
        if !outcomes.isEmpty { o["outcomes"] = .array(outcomes.map { .object($0.json) }) }
        if let verdictWeek { o["verdictWeek"] = .string(verdictWeek) }
        if let verdictGrade { o["verdictGrade"] = .string(verdictGrade.rawValue) }
        if let commendation { o["commendation"] = .string(commendation) }
        if let medal { o["medal"] = .string(medal) }
        if let undid { o["undid"] = .string(undid) }
        if let cost { o["cost"] = .double(cost) }
        if !photos.isEmpty { o["photos"] = .array(photos.map(JSONValue.string)) }
        return o
    }
}
