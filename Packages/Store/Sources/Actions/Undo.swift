import Foundation
import Store

/// One part of taking a change back. Undo is the action's own inverse: delete what it made, restore what it
/// changed. A habit's `createdAt` is never rewritten, so its colour (its place in creation order) never moves.
public enum UndoStep: Equatable, Sendable {
    /// Refused as `has_entries` once the habit has an entry.
    case deleteHabit(id: String)
    case restoreHabit(Habit)
    case setArchived(id: String, archived: Bool)
    case deleteEntry(id: String)
    /// Back to `previous` in the parts the action changed: a legacy value it left alone is never rewritten.
    case restoreEntry(previous: Entry, measure: Bool, time: Bool, content: Bool)
    case recreateEntry(Entry)
    case deleteDayNote(id: String)
    /// `exists`: the note is there now, so this replaces its envelope; else it is made again.
    case restoreDayNote(DayNote, exists: Bool)
    /// A born-sealed record the action made.
    case deleteRecord(RecordRef)
    /// `exists`: the record is there now, so this replaces its envelope; else it is made again as it was.
    case restoreRecord(SealedRecord, exists: Bool)
    /// `appState.areas` as it was; nil: the person had not chosen.
    case restoreAreas([String]?)
    /// The coach state's saved foods and usuals as they were, written over the `rev` read.
    case restoreFoods([CoachState.Food], usuals: [CoachState.HabitUsual])
    /// The coach state's plan parts as a plan or session action found them.
    case restorePlan(PlanUndo)
}

public struct UndoToken: Equatable, Sendable {
    public let id: String
    public let action: ActionID
    public let expires: Date
    public let summary: String
    let steps: [UndoStep]
    /// Each touched record as the action left it; nil where the action deleted it.
    let expect: [RecordRef: String?]

    public static func == (a: UndoToken, b: UndoToken) -> Bool {
        a.id == b.id && a.action == b.action && a.expires == b.expires && a.steps == b.steps && a.expect == b.expect
    }
}

/// The tokens this device holds. Sealed, durable tokens on `coachThread` messages arrive with the conversation
/// (M3); until then a token lasts as long as the app runs.
public final class UndoShelf: @unchecked Sendable {
    private let lock = NSLock()
    private var tokens: [String: UndoToken] = [:]

    public init() {}

    func put(_ t: UndoToken) { lock.withLock { tokens[t.id] = t } }
    func take(_ id: String) -> UndoToken? { lock.withLock { tokens.removeValue(forKey: id) } }
    public func token(_ id: String) -> UndoToken? { lock.withLock { tokens[id] } }
}

/// `undo {token}`: itself an action, so the coach and every screen take a change back the same way.
public enum UndoAction: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var token: String
        public init(token: String) { self.token = token }
    }

    public static let id = ActionID("undo")
    public static let policy = ApplyPolicy.now(undo: 0)
    public static let entryPoints: [EntryPoint] = [.route("undoBar"), .coach, .widget, .watch]
    public static let schema = Schema.object(properties: [("token", .string(minUTF16: 1))], required: ["token"])
    public static let codes: [RefusalCode] = [.shape, .gone, .changed, .expired, .hasEntries]

    public static func check(_ input: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        guard let t = ctx.shelf?.token(input.token) else { return [.gone] }
        if ctx.now > t.expires { return [.expired] }
        let restoresFoods = t.steps.contains { if case .restoreFoods = $0 { true } else { false } }
        for (ref, expected) in t.expect {
            // The coach state's fingerprint is the foods'; a plan step's own parts check is `stillAsLeft`, below.
            if ref.collection == .coachState && !restoresFoods { continue }
            let now = try await Fingerprint.current(ref, in: journal)
            if now == expected { continue }
            return [expected != nil && now == nil ? .gone : .changed]
        }
        for case .deleteHabit(let id) in t.steps where try await journal.hasEntries(habitID: id) {
            return [.hasEntries]
        }
        for case .restorePlan(let u) in t.steps where !(try await u.stillAsLeft(in: journal)) { return [.changed] }
        return []
    }

    public static func apply(_ input: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        guard let t = ctx.shelf?.token(input.token) else { throw UndoGone() }
        var writes: [DocumentWrite] = []
        for step in t.steps {
            switch step {
            case .deleteHabit(let id):
                writes.append(Writes.delete(.vices, id: id))
            case .restoreHabit(let h):
                writes.append(try Writes.updateHabit(h, sealer: sealer))
            case .setArchived(let id, let archived):
                writes.append(Writes.archiveHabit(id: id, archived: archived))
            case .deleteEntry(let id):
                writes.append(Writes.delete(.activities, id: id))
            case .restoreEntry(let e, let measure, let time, let content):
                // An amount is never removed once written, so a whole number that replaces one keeps it.
                let current = try await journal.entry(id: e.id)
                let stored = Measure(quantity: Int(e.quantity), amount: e.amount)
                    .stored(keepAmount: current?.amount != nil)
                writes.append(
                    try Writes.updateEntry(
                        id: e.id, measure: measure ? stored : nil, createdAt: time ? e.createdAt.date : nil,
                        content: content ? e.content : nil, sealer: sealer))
            case .recreateEntry(let e):
                writes.append(
                    try Writes.createEntry(
                        id: e.id, ownerID: e.ownerID, viceID: e.viceID,
                        measure: Measure(quantity: Int(e.quantity), amount: e.amount).stored(),
                        createdAt: e.createdAt.date, content: e.content, sealer: sealer))
            case .deleteDayNote(let id):
                writes.append(Writes.delete(.dayNotes, id: id))
            case .deleteRecord(let ref):
                writes.append(Writes.delete(ref.collection, id: ref.id))
            case .restoreRecord(let r, let exists):
                guard let content = r.opened else { throw WriteRefusal.locked }
                writes.append(
                    exists
                        ? try Writes.updateRecord(r.collection, id: r.id, content: content, sealer: sealer)
                        : try Writes.recreateRecord(r, sealer: sealer))
            case .restoreAreas(let areas):
                try await AreasSet.restore(areas, in: journal, ctx: ctx, sealer: sealer)
            case .restoreFoods(let foods, let usuals):
                try await FoodRules.commit(UndoAction.id, in: journal, ctx: ctx, sealer: sealer) { s in
                    s.foods = foods
                    s.usuals = usuals
                }
            case .restorePlan(let u):
                try await u.restore(in: journal, ctx: ctx, sealer: sealer)
            case .restoreDayNote(let n, let exists):
                guard let day = DayKey(parsing: n.day) else { throw UndoGone() }
                writes.append(
                    try Writes.setDayNote(
                        ownerID: n.ownerID, day: day, content: n.content, replacing: exists, sealer: sealer))
            }
        }
        _ = ctx.shelf?.take(input.token)
        return Change(writes: writes, refs: Array(t.expect.keys), undo: nil)
    }

    public static func summary(_ input: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        "Undone: " + (ctx.shelf?.token(input.token)?.summary ?? "the change")
    }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .shape: "That undo didn't name a change."
        case .gone: "That change can no longer be undone here. Edit or delete the record itself."
        case .changed: "That record has changed since, so Undo would lose the newer change. Edit it instead."
        case .expired: "Undo has run out for that change. Edit or delete the record itself."
        case .hasEntries: "That habit has entries now, so it stays. Archive it instead."
        case .long: "What that change replaced is too long to save again. Edit the record itself."
        case .locked: "That record can't be opened on this phone yet, so it can't be put back here."
        case .amount: "That entry's old amount can't be saved again. Edit the entry itself."
        default: nil
        }
    }
}

struct UndoGone: Error {}
