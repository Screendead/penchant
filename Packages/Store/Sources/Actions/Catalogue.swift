import Foundation
import Store

/// Every action this build has. The registry test walks this list; the schema file is generated from it.
public enum Catalogue {
    public static var all: [any Action.Type] {
        [
            HabitCreate.self, HabitEdit.self, HabitArchive.self, HabitUnarchive.self, HabitSetLine.self,
            EntryLog.self, EntryEdit.self, EntryDelete.self, EntrySetContext.self,
            DayNoteSet.self, DayMarkClean.self, NoteFollowUp.self,
            UrgeLog.self, UrgeResolve.self, UrgeEdit.self, UrgeDelete.self, CheckInAnswer.self,
            MoodNew.self, MoodEdit.self, MoodDelete.self, MoodMissed.self,
            WeightLog.self, WeightFix.self, WeightDelete.self, WorkoutLog.self,
            UndoAction.self,
        ] + areas.flatMap(\.actions)
    }

    /// The switch build's actions, each list in its owner's file so no two owners edit this one.
    static var areas: [ActionArea] {
        [.meals, .foods, .usuals, .nutrition, .training, .plan, .sessions, .sessionRecord, .thread, .screenTime, .chosenAreas, .kitchen, .mealPlans, .shopping,
            .children, .household, .dinners, .export, .diagnostics, .markers, .callIt, .coachBook, .photos]
    }

    public static func action(_ id: ActionID) -> (any Action.Type)? { all.first { $0.id == id } }

    static let missingWords = "That couldn't be done."

    // MARK: actions.schema.json

    /// What the server reads: each coach tool's input schema, policy and refusal codes. The UI-only actions are only
    /// named, in `pageOnly`, so the server can never offer them as tools and its test asks why each is left out.
    public static var schemaFile: JSONValue {
        var actions = JSONObject()
        for a in infos.sorted(by: { $0.id < $1.id }) where a.entryPoints.contains(.coach) {
            actions[a.id.rawValue] = .object(
                JSONObject([
                    "policy": .string(a.policy.name),
                    "refusals": .array(a.codes.sorted().map { .string($0.rawValue) }),
                    "input": a.schema.json,
                ]))
        }
        return .object(
            JSONObject([
                "v": .int(1),
                "about": .string(
                    "Generated from the Swift action types (Packages/Store, target Actions); do not edit. x-maxUtf16 and x-minUtf16 bound strings in UTF-16 units; x-refusal names the code a failing node refuses with, else shape."
                ),
                "actions": .object(actions),
                "pageOnly": .array(infos.filter(\.policy.pageOnly).map(\.id).sorted().map { .string($0.rawValue) }),
            ]))
    }

    // MARK: Refused writes

    /// What each action's write was, for the line that says a write the server refused.
    static var what: [ActionID: String] { core.merging(areas.flatMap(\.what)) { a, _ in a } }

    static let core: [ActionID: String] = [
        HabitCreate.id: "A new habit",
        HabitEdit.id: "A change to a habit",
        HabitArchive.id: "Archiving a habit",
        HabitUnarchive.id: "Bringing back a habit",
        HabitSetLine.id: "A habit's line",
        EntryLog.id: "An entry",
        EntryEdit.id: "A change to an entry",
        EntryDelete.id: "Deleting an entry",
        EntrySetContext.id: "What was going on for an entry",
        DayNoteSet.id: "A day's note",
        DayMarkClean.id: "A clean day",
        NoteFollowUp.id: "An answer to a follow-up",
        UrgeLog.id: "An urge",
        UrgeResolve.id: "How an urge went",
        UrgeEdit.id: "An urge",
        UrgeDelete.id: "An urge",
        CheckInAnswer.id: "A check-in",
        MoodNew.id: "A mood",
        MoodEdit.id: "A change to a mood",
        MoodDelete.id: "Deleting a mood",
        MoodMissed.id: "A mood not given",
        WeightLog.id: "A weight",
        WeightFix.id: "A change to a weigh-in",
        WeightDelete.id: "Deleting a weigh-in",
        WorkoutLog.id: "A workout",
        UndoAction.id: "An undo",
    ]

    /// The words for a write the store reports refused after it left this phone: each action names its own
    /// write, and each store code its own reason.
    public static func refusedWords(action: String, code: Store.RefusalCode) -> String? {
        guard let what = what[ActionID(action)] else { return nil }
        switch code {
        case .refusedByServer: return "\(what) wasn't saved: the server refused it. Try it again."
        case .missing: return "\(what) wasn't saved: what it changed was already gone from the server."
        case .notLanded: return "\(what) didn't reach the server while Penchant was closed. Try it again."
        case .conflict: return "\(what) wasn't saved: it changed on another device first. Try it again."
        }
    }

    public static func refusedWords(_ r: Store.Refusal) -> String? { refusedWords(action: r.line.action, code: r.code) }
}

/// One action's description as plain values, so lists of actions need no existential.
public struct ActionInfo: Sendable {
    public let id: ActionID
    public let policy: ApplyPolicy
    public let entryPoints: [EntryPoint]
    public let schema: Schema
    public let codes: [RefusalCode]
    public let words: @Sendable (RefusalCode) -> String?
    /// The schema's refusal for an encoded input, or nil when it fits.
    public let stateless: @Sendable (Data) -> RefusalCode?

    public init<A: Action>(_ a: A.Type) {
        id = A.id
        policy = A.policy
        entryPoints = A.entryPoints
        schema = A.schema
        codes = A.codes
        words = { A.words($0) }
        stateless = { A.stateless($0) }
    }
}

extension Catalogue {
    public static var infos: [ActionInfo] { all.map { ActionInfo($0) } }
    public static func info(_ id: ActionID) -> ActionInfo? { infos.first { $0.id == id } }
}

/// One owner's actions and the words for a refused write of each. `what` pairs an action id with "A meal",
/// "A change to a saved food".
public struct ActionArea: Sendable {
    public var actions: [any Action.Type]
    public var what: [(ActionID, String)]
    public init(actions: [any Action.Type] = [], what: [(ActionID, String)] = []) {
        self.actions = actions
        self.what = what
    }
}
