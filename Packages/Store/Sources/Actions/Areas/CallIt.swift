import Foundation
import Store

extension ActionArea {
    /// Call it's weekly guesses (`calls/{uid}_{the week's Monday}`).
    static var callIt: ActionArea { ActionArea(
            actions: [CallItGuess.self, CallItTakeOver.self],
            what: [(CallItGuess.id, "A guess for the week"), (CallItTakeOver.id, "Older guesses")]) }
}

/// `callIt.guess`: a range for one habit's week, or for the week's training sessions, open from its Monday to the end of its Sunday. A second guess for
/// the same habit replaces the first and moves its day, so the score can tell how late it came.
public enum CallItGuess: Action {
    public struct Input: Codable, Sendable, Equatable {
        /// The week's Monday.
        public var week: String
        public var habitId: String
        public var low: Int64
        public var high: Int64
        /// The best guess in the range.
        public var mid: Int64?
        public init(week: String, habitId: String, low: Int64, high: Int64, mid: Int64? = nil) {
            self.week = week
            self.habitId = habitId
            self.low = low
            self.high = high
            self.mid = mid
        }
    }

    /// Far past any week anyone logs; it only keeps the stored numbers small.
    static let most: Int64 = 100_000

    public static let id = ActionID("callIt.guess")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("week"), .coach]
    public static let schema = Schema.object(
        properties: [
            ("week", RecordRules.day), ("habitId", RecordRules.id),
            ("low", .integer(minimum: 0, maximum: most, refusal: .range)),
            ("high", .integer(minimum: 0, maximum: most, refusal: .range)),
            ("mid", .integer(minimum: 0, maximum: most, refusal: .range)),
        ],
        required: ["week", "habitId", "low", "high"])
    public static let codes: [RefusalCode] = [.shape, .weekStart, .closed, .range, .unknownHabit, .locked]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        guard let week = DayKey(parsing: i.week) else { return [.shape] }
        if PlanRules.monday(of: week) != week { return [.weekStart] }
        if week != PlanRules.monday(of: ctx.today) { return [.closed] }
        if i.low < 0 || i.high > most || i.low > i.high { return [.range] }
        if let mid = i.mid, mid < i.low || mid > i.high { return [.range] }
        if i.habitId != CallGuess.sessions, try await !journal.habits().contains(where: { $0.id == i.habitId }) { return [.unknownHabit] }
        let id = WeekCalls.id(ownerID: ctx.person, week: week)
        if try await journal.record(.calls, id: id)?.locked == true { return [.locked] }
        return []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        guard let week = DayKey(parsing: i.week) else { throw UndoGone() }
        let id = WeekCalls.id(ownerID: ctx.person, week: week)
        let ref = RecordRef(.calls, id)
        let guess = CallGuess(habitID: i.habitId, low: Int(i.low), high: Int(i.high), mid: i.mid.map(Int.init), madeOn: ctx.today)
        if let old = try await journal.record(.calls, id: id) {
            let held = old.weekCalls ?? WeekCalls(week: week, guesses: [])
            let write = try Writes.updateRecord(.calls, id: id, content: held.setting(guess).content, sealer: sealer)
            return Change(writes: [write], refs: [ref], undo: [.restoreRecord(old, exists: true)])
        }
        let content = WeekCalls(week: week, guesses: [guess]).content
        let write = try Writes.createRecord(.calls, id: id, ownerID: ctx.person, createdAt: ctx.now, content: content, sealer: sealer)
        return Change(writes: [write], refs: [ref], undo: [.deleteRecord(ref)])
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        let range = i.low == i.high ? "\(i.low)" : "\(i.low) to \(i.high)"
        return "Called it: \(range) this week."
    }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .weekStart: "A week's guess is filed under its Monday."
        case .closed: "That week isn't open for a guess. Guess this week instead."
        case .range: "The low end has to be at or under the high end."
        default: RecordRules.words(code, thing: "guess")
        }
    }
}

/// `callIt.takeOver`: the guesses the older app kept on this phone, into their weeks. A guess a week already holds for
/// the same habit stays. Quiet, once: no Undo.
public enum CallItTakeOver: Action {
    public struct Guess: Codable, Sendable, Equatable {
        public var habitId: String
        public var low: Int64
        public var high: Int64
        public var mid: Int64?
        public init(habitId: String, low: Int64, high: Int64, mid: Int64? = nil) {
            self.habitId = habitId
            self.low = low
            self.high = high
            self.mid = mid
        }
    }

    public struct Week: Codable, Sendable, Equatable {
        public var week: String
        public var madeOn: String
        public var guesses: [Guess]
        public init(week: String, madeOn: String, guesses: [Guess]) {
            self.week = week
            self.madeOn = madeOn
            self.guesses = guesses
        }
    }

    public struct Input: Codable, Sendable, Equatable {
        public var weeks: [Week]
        public init(weeks: [Week]) { self.weeks = weeks }
    }

    public static let id = ActionID("callIt.takeOver")
    public static let policy = ApplyPolicy.uiOnly
    public static let entryPoints: [EntryPoint] = [.route("launch")]
    static let guess = Schema.object(
        properties: [
            ("habitId", RecordRules.id), ("low", .integer(minimum: 0, maximum: CallItGuess.most)),
            ("high", .integer(minimum: 0, maximum: CallItGuess.most)), ("mid", .integer(minimum: 0, maximum: CallItGuess.most)),
        ], required: ["habitId", "low", "high"])
    static let week = Schema.object(
        properties: [("week", RecordRules.day), ("madeOn", RecordRules.day), ("guesses", .array(items: guess, maxItems: 200))],
        required: ["week", "madeOn", "guesses"])
    public static let schema = Schema.object(properties: [("weeks", .array(items: week, maxItems: 600))], required: ["weeks"])
    public static let codes: [RefusalCode] = [.shape]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        i.weeks.allSatisfy { w in
            DayKey(parsing: w.week).map { PlanRules.monday(of: $0) == $0 } == true && DayKey(parsing: w.madeOn) != nil
                && w.guesses.allSatisfy { g in g.low <= g.high && g.mid.map { g.low <= $0 && $0 <= g.high } ?? true }
        } ? [] : [.shape]
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        var writes: [DocumentWrite] = []
        var refs: [RecordRef] = []
        for w in i.weeks {
            guard let monday = DayKey(parsing: w.week), let made = DayKey(parsing: w.madeOn) else { continue }
            let id = WeekCalls.id(ownerID: ctx.person, week: monday)
            let old = try await journal.record(.calls, id: id)
            if old?.locked == true { continue }
            var week = old?.weekCalls ?? WeekCalls(week: monday, guesses: [])
            let held = Set(week.guesses.map(\.habitID))
            let new = w.guesses.filter { !held.contains($0.habitId) }
            if new.isEmpty { continue }
            for g in new { week = week.setting(CallGuess(habitID: g.habitId, low: Int(g.low), high: Int(g.high), mid: g.mid.map(Int.init), madeOn: made)) }
            writes.append(
                old == nil
                    ? try Writes.createRecord(.calls, id: id, ownerID: ctx.person, createdAt: ctx.now, content: week.content, sealer: sealer)
                    : try Writes.updateRecord(.calls, id: id, content: week.content, sealer: sealer))
            refs.append(RecordRef(.calls, id))
        }
        return Change(writes: writes, refs: refs, undo: nil)
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        "Brought over your weekly guesses."
    }

    public static func words(_ code: RefusalCode) -> String? { CallItGuess.words(code) }
}
