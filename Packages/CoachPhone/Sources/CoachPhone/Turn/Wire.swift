import Foundation

// The Claude tier's wire (`coach-brain.md` section 6): what the phone sends to `coachTurn` and what streams back.
// The same shapes are the server's; `fixtures/coach/` pins them for both sides.

public enum WireValue: Codable, Sendable, Equatable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([WireValue])
    case object([String: WireValue])

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() {
            self = .null
        } else if let b = try? c.decode(Bool.self) {
            self = .bool(b)
        } else if let n = try? c.decode(Double.self) {
            self = .number(n)
        } else if let s = try? c.decode(String.self) {
            self = .string(s)
        } else if let a = try? c.decode([WireValue].self) {
            self = .array(a)
        } else {
            self = .object(try c.decode([String: WireValue].self))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let b): try c.encode(b)
        case .number(let n): try c.encode(n)
        case .string(let s): try c.encode(s)
        case .array(let a): try c.encode(a)
        case .object(let o): try c.encode(o)
        }
    }

    public subscript(key: String) -> WireValue? { if case .object(let o) = self { o[key] } else { nil } }
    public var string: String? { if case .string(let s) = self { s } else { nil } }
    public var number: Double? { if case .number(let n) = self { n } else { nil } }
    public var array: [WireValue]? { if case .array(let a) = self { a } else { nil } }
}

/// The consent's areas (`coach-brain.md` section 9), in the order the page lists them.
public enum CoachArea: String, Codable, CaseIterable, Sendable {
    case habits, food, training, mood, notes, health, calendar, findings
}

/// `{version, areas, at}`: switches, not journal content.
public struct ConsentRecord: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    public var version: Int
    public var areas: Set<CoachArea>
    /// Milliseconds since 1970.
    public var at: Int64

    public init(version: Int = ConsentRecord.currentVersion, areas: Set<CoachArea>, at: Date) {
        self.version = version
        self.areas = areas
        self.at = Int64(at.timeIntervalSince1970 * 1000)
    }
}

/// The server's specialists. M3 builds answer `talk` (general), `log`, `ask`, `notes`, `tags` and `names`.
public enum Ability: String, Codable, CaseIterable, Sendable {
    case talk, log, ask, look, letter, week, notes, tags, names, label, none

    /// Phone-tool rounds a turn may take (`coach-brain.md` section 6).
    public var rounds: Int {
        switch self {
        case .talk, .ask: 3
        case .look: 6
        default: 0
        }
    }
}

public enum Trigger: String, Codable, Sendable {
    case message, note, retry, notWhatIMeant, olderNotes, tidyTags, habitNames
    /// The phone's ask for the next day of a meal plan, answered by `talk`'s food variant.
    case planDay
    /// `coachLong` only: ask handed the question on to the deeper look.
    case escalate
    /// `coachLong` only: the weekly read on the first open after a week ends. The server refuses it as `enough` when
    /// it would take the day's last quarter.
    case weekReady
    /// A session's bound broke; `talk`'s train variant answers with one `session.decide`.
    case breach
    /// The coach runs the plan and a week it serves is not written, or the setup questions were just finished.
    case weekStart, intakeDone
    /// The coach speaks first: about a session just logged, with the verdict on a week that is over, or because a check-in
    /// it set came due.
    case afterSession, weekReview, checkInDue
}

public enum CoachCallable: String, Sendable { case coachTurn, coachLong }

/// What this build can apply and draw. The server refuses the model anything not listed here.
public enum CoachCaps {
    public static let version = 1
    public static let family = "coach1"
    /// Block types this build draws.
    public static let blocks = [
        "text", "receipt", "confirm", "review", "link", "stat", "replies", "flow", "checkIn", "day", "needs", "notice",
        "consent", "chart", "table", "note", "question",
    ]
    /// Route constants a `link` or `flow` block may name.
    public static let routes = [
        "today", "coach", "habit", "settings", "settings.reminders", "settings.appearance", "settings.tracking",
        "settings.you", "settings.privacy", "settings.leaves", "settings.data", "settings.about", "log", "consent",
        "tagTidy",
    ]
    public static var all: [String] {
        [family] + abilities + mealPlanActions + patternActions + (blocks + switchBlocks + mealPlanBlocks + patternBlocks).map { "block." + $0 }
            + (routes + switchRoutes + historyRoutes + mealPlanRoutes + accountRoutes + patternRoutes + photoRoutes).map { "route." + $0 }
    }
}

public struct CardHabit: Codable, Equatable, Sendable {
    public var n: Int
    public var name: String
    public var unit: String
    public var archived: Bool

    public init(n: Int, name: String, unit: String, archived: Bool) {
        self.n = n
        self.name = name
        self.unit = unit
        self.archived = archived
    }
}

public struct CardTurn: Codable, Equatable, Sendable {
    public enum Who: String, Codable, Sendable { case person, coach }
    public var who: Who
    public var ability: Ability?
    public var text: String
    /// The areas the stored turn drew on; a turn with an unticked one is left off the card.
    public var areas: [CoachArea]

    public init(who: Who, ability: Ability? = nil, text: String, areas: [CoachArea] = []) {
        self.who = who
        self.ability = ability
        self.text = text
        self.areas = areas
    }
}

/// The small context sent on every call (`coach-brain.md` section 10).
public struct ContextCard: Codable, Equatable, Sendable {
    /// Milliseconds since 1970.
    public var now: Int64
    public var timeZone: String
    public var locale: String
    public var units: String
    public var country: String?
    public var areas: [CoachArea]
    /// "training", "food", "mood", "session", "notes": what exists in this journal.
    public var has: [String: Bool]
    /// Only while Habits is ticked.
    public var habits: [CardHabit]?
    /// Today's Needs as kinds.
    public var needs: [String]
    /// The last six Claude turns, never a phone-tier one.
    public var recent: [CardTurn]
    public var hint: WireValue?

    public init(
        now: Date, timeZone: String, locale: String, units: String, country: String? = nil, areas: [CoachArea],
        has: [String: Bool] = [:], habits: [CardHabit]? = nil, needs: [String] = [], recent: [CardTurn] = [],
        hint: WireValue? = nil
    ) {
        self.now = Int64(now.timeIntervalSince1970 * 1000)
        self.timeZone = timeZone
        self.locale = locale
        self.units = units
        self.country = country
        self.areas = areas
        self.has = has
        self.habits = habits
        self.needs = needs
        self.recent = recent
        self.hint = hint
    }
}

public struct ToolCall: Codable, Equatable, Sendable {
    public var id: String
    /// "run_queries", "look_up", "see_photos".
    public var tool: String
    public var input: WireValue

    public init(id: String, tool: String, input: WireValue) {
        self.id = id
        self.tool = tool
        self.input = input
    }
}

public struct ToolResult: Codable, Equatable, Sendable {
    public var id: String
    public var tool: String
    public var output: WireValue
    /// The areas the output holds; counted in the "what I read" line.
    public var areas: [CoachArea]
    /// A code when the phone would not run it: "area", "unknown_tool", "too_slow", "too_big", "not_read_only".
    public var refused: String?

    public init(id: String, tool: String, output: WireValue = .null, areas: [CoachArea] = [], refused: String? = nil) {
        self.id = id
        self.tool = tool
        self.output = output
        self.areas = areas
        self.refused = refused
    }
}

public struct TurnRequest: Codable, Equatable, Sendable {
    public var v: Int
    public var caps: [String]
    /// A retry with the same id is not charged twice.
    public var turnId: String
    public var round: Int
    /// Nil lets the router choose.
    public var ability: Ability?
    public var trigger: Trigger
    public var text: String?
    public var card: ContextCard
    /// Data attached for this round, by part name; each part's area is ticked.
    public var parts: [String: WireValue]
    /// The server's transcript for this turn, returned untouched.
    public var carry: String?
    public var toolResults: [ToolResult]
    /// With `ability` talk: which coach answers, when the phone can tell. The server's router is then skipped.
    public var domain: TalkDomain?
}

/// Talk's coaches: the journal's (habits, entries, moods, settings), food's and training's.
public enum TalkDomain: String, Codable, Sendable { case general, food, train }

public enum Stage: String, Codable, Sendable { case routing, reading, counting, writing }

public struct AllowanceBand: Codable, Equatable, Sendable {
    public enum Level: String, Codable, Sendable { case plenty, low, spent }
    public var level: Level
    /// When a spent allowance returns, milliseconds since 1970.
    public var returnsAt: Int64?
    /// The finer band for words: plenty, twoThirds, oneThird, low or spent. Nil from a server that predates it.
    public var share: String?

    public init(_ level: Level, returnsAt: Date? = nil, share: String? = nil) {
        self.level = level
        self.returnsAt = returnsAt.map { Int64($0.timeIntervalSince1970 * 1000) }
        self.share = share
    }

    public static let plenty = AllowanceBand(.plenty)
    public var returns: Date? { returnsAt.map { Date(timeIntervalSince1970: Double($0) / 1000) } }
}

/// Why a turn ended. Every case has words in the app; a known reason never shows the generic failure.
public enum Reason: String, Codable, CaseIterable, Sendable {
    case ok
    /// The router was unsure; `clarify` holds the question. Not charged.
    case clarify
    case stopped
    case unverified, guest, noConsent, areaMissing
    case offline, timeout, busy, full, noKey
    /// The day's allowance is spent.
    case enough
    case refusal, notAboutJournalOrApp, unsafe, unclear
    case needsUpdate, invalid, apiError, appCheck
    case other
}

public struct Clarify: Codable, Equatable, Sendable {
    public var question: String
    public var options: [Ability]

    public init(question: String, options: [Ability]) {
        self.question = question
        self.options = options
    }
}

/// One block as the server sends it: `type`, `id`, `alt`, and the type's own fields.
public struct WireBlock: Codable, Equatable, Sendable {
    public var type: String
    public var id: String
    /// One plain sentence, shown when the build cannot draw the block.
    public var alt: String
    public var fields: WireValue

    public init(type: String, id: String, alt: String, fields: WireValue = .object([:])) {
        self.type = type
        self.id = id
        self.alt = alt
        self.fields = fields
    }

    // On the wire a block is flat: its own fields sit beside `type`, `id` and `alt`.
    public init(from decoder: Decoder) throws {
        var all = try decoder.singleValueContainer().decode([String: WireValue].self)
        type = all.removeValue(forKey: "type")?.string ?? ""
        id = all.removeValue(forKey: "id")?.string ?? ""
        alt = all.removeValue(forKey: "alt")?.string ?? ""
        fields = .object(all)
    }

    public func encode(to encoder: Encoder) throws {
        var all: [String: WireValue] = [:]
        if case .object(let o) = fields { all = o }
        all["type"] = .string(type)
        all["id"] = .string(id)
        all["alt"] = .string(alt)
        var c = encoder.singleValueContainer()
        try c.encode(all)
    }
}

public struct ProposedAction: Codable, Equatable, Sendable {
    /// A catalogue id: "entry.log".
    public var tool: String
    public var input: WireValue

    public init(tool: String, input: WireValue) {
        self.tool = tool
        self.input = input
    }
}

/// The reply envelope (`coach-kit-and-actions.md` 5.1).
public struct Reply: Codable, Equatable, Sendable {
    public var v: Int
    public var text: String
    public var blocks: [WireBlock]
    public var actions: [ProposedAction]
    /// `coachLong`'s checked values beside the text (`docs/architecture/server.md`): `letter {sections, toTest,
    /// quotes, withheld, left}`, `week {verdict, text}`, `finding {headline, body, restsOn}`.
    public var letter: WireValue?
    public var week: WireValue?
    public var finding: WireValue?

    public init(
        v: Int = 1, text: String, blocks: [WireBlock] = [], actions: [ProposedAction] = [], letter: WireValue? = nil,
        week: WireValue? = nil, finding: WireValue? = nil
    ) {
        self.v = v
        self.text = text
        self.blocks = blocks
        self.actions = actions
        self.letter = letter
        self.week = week
        self.finding = finding
    }
}

public struct TurnDone: Codable, Equatable, Sendable {
    public var reason: Reason
    public var reply: Reply?
    /// The specialist that answered.
    public var ability: Ability?
    public var clarify: Clarify?
    public var left: AllowanceBand
    /// A letter that failed its checks: each withheld passage's kind and check code, never its text.
    public var withheld: WireValue?

    public init(
        reason: Reason = .ok, reply: Reply? = nil, ability: Ability? = nil, clarify: Clarify? = nil,
        left: AllowanceBand = .plenty, withheld: WireValue? = nil
    ) {
        self.reason = reason
        self.reply = reply
        self.ability = ability
        self.clarify = clarify
        self.left = left
        self.withheld = withheld
    }
}

public enum TurnEvent: Equatable, Sendable {
    case status(Stage, detail: String?)
    /// A prose delta; `talk` only.
    case text(String)
    /// A block of the reply that needs nothing more, drawn before the words are done; `done` holds it again.
    case block(WireBlock)
    /// Run these on the phone and call again with the results. `ability`: the one the server's router chose.
    case need(tools: [ToolCall], carry: String, ability: Ability? = nil)
    case done(TurnDone)
}

/// A streamed chunk or the final result as JSON: `type` is "status", "text", "block", "need" or "done".
public struct WireEvent: Codable, Sendable {
    public var type: String
    public var stage: Stage?
    public var detail: String?
    public var text: String?
    public var block: WireBlock?
    public var tools: [ToolCall]?
    public var carry: String?
    /// A raw value, so an ability this build does not know reads as none rather than failing the event.
    public var ability: String?
    public var done: TurnDone?

    public init(_ event: TurnEvent) {
        switch event {
        case .status(let stage, let detail):
            type = "status"
            self.stage = stage
            self.detail = detail
        case .text(let words):
            type = "text"
            text = words
        case .block(let block):
            type = "block"
            self.block = block
        case .need(let tools, let carry, let ability):
            type = "need"
            self.tools = tools
            self.carry = carry
            self.ability = ability?.rawValue
        case .done(let done):
            type = "done"
            self.done = done
        }
    }

    /// Nil for a type this build does not know; the client skips it.
    public var event: TurnEvent? {
        switch type {
        case "status": stage.map { .status($0, detail: detail) }
        case "text": text.map { .text($0) }
        case "block": block.map { .block($0) }
        case "need": tools.map { .need(tools: $0, carry: carry ?? "", ability: ability.flatMap(Ability.init(rawValue:))) }
        case "done": done.map { .done($0) }
        default: nil
        }
    }
}
