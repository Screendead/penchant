import Foundation
import Store

extension ActionArea {
    /// Sealing a day's Screen Time steps into the journal.
    static var screenTime: ActionArea {
        ActionArea(actions: [ScreenDayKeep.self], what: [(ScreenDayKeep.id, "A day's screen time")])
    }
}

/// `screenTime.keepDay`: the steps of the Screen Time ladder passed on one local day, in `screenDays/{uid}_{day}`.
/// Each step is kept once, at the first time it was passed, so keeping the same steps again changes nothing.
public enum ScreenDayKeep: Action {
    public struct Step: Codable, Sendable, Equatable {
        public var step: Int64
        /// Milliseconds since 1970.
        public var at: Int64
        public init(step: Int64, at: Int64) {
            self.step = step
            self.at = at
        }
    }

    public struct Input: Codable, Sendable, Equatable {
        public var day: String
        public var steps: [Step]
        public init(day: String, steps: [Step]) {
            self.day = day
            self.steps = steps
        }
    }

    public static let id = ActionID("screenTime.keepDay")
    public static let policy = ApplyPolicy.uiOnly
    public static let entryPoints: [EntryPoint] = [.route("screenTime.seal")]
    public static let schema = Schema.object(
        properties: [
            ("day", RecordRules.day),
            (
                "steps",
                .array(
                    items: .object(
                        properties: [
                            ("step", .integer(minimum: 1, maximum: 24 * 60, refusal: .shape)),
                            ("at", .integer(minimum: 0, refusal: .shape)),
                        ], required: ["step", "at"]), maxItems: 64)
            ),
        ], required: ["day", "steps"])
    public static let codes: [RefusalCode] = [.shape, .locked]

    public static func recordID(person: String, day: DayKey) -> String { "\(person)_\(day.text)" }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        guard let day = DayKey(parsing: i.day), !i.steps.isEmpty else { return [.shape] }
        let old = try await journal.record(.screenDays, id: recordID(person: ctx.person, day: day))
        return old?.locked == true ? [.locked] : []
    }

    /// The stored steps with `adding` folded in: one per step, the earliest time, in ladder order.
    static func merged(_ stored: [Step], _ adding: [Step]) -> [Step] {
        var first: [Int64: Int64] = [:]
        for s in stored + adding { first[s.step] = min(first[s.step] ?? s.at, s.at) }
        return first.keys.sorted().map { Step(step: $0, at: first[$0]!) }
    }

    static func steps(_ content: JSONObject?) -> [Step] {
        let list: [JSONValue] = (content?["steps"]).flatMap { $0.array } ?? []
        return list.compactMap { v in
            guard let o = v.object, let step = o["step"]?.int, let at = o["at"]?.int else { return nil }
            return Step(step: step, at: at)
        }
    }

    static func content(day: DayKey, _ steps: [Step]) -> JSONObject {
        JSONObject([
            "v": .int(1), "day": .string(day.text),
            "steps": .array(steps.map { .object(JSONObject(["step": .int($0.step), "at": .int($0.at)])) }),
        ])
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        guard let day = DayKey(parsing: i.day) else { throw WriteRefusal.badShape }
        let id = recordID(person: ctx.person, day: day)
        let ref = RecordRef(.screenDays, id)
        if let old = try await journal.record(.screenDays, id: id) {
            let stored = steps(old.opened)
            let next = merged(stored, i.steps)
            guard next != stored else { return Change(writes: [], refs: [ref], undo: nil) }
            let write = try Writes.updateRecord(.screenDays, id: id, content: content(day: day, next), sealer: sealer)
            return Change(writes: [write], refs: [ref], undo: nil)
        }
        let next = merged([], i.steps)
        let first = Date(timeIntervalSince1970: Double(next.map(\.at).min() ?? RecordRules.ms(ctx.now)) / 1000)
        let write = try Writes.createRecord(
            .screenDays, id: id, ownerID: ctx.person, createdAt: first, content: content(day: day, next), sealer: sealer)
        return Change(writes: [write], refs: [ref], undo: nil)
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String { "Saved." }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .shape: "That isn't a day of screen time."
        case .locked: "That day's screen time can't be opened on this phone yet."
        default: TrainingWords.common(code)
        }
    }
}
