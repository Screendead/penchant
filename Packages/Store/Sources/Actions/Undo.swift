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
    /// One intake answer as it was (nil: not answered), while it is still the one the action left.
    case restoreAnswer(id: String, was: JSONValue?, left: JSONValue)
    /// The coach state's saved foods and usuals as they were, written over the `rev` read. `unshared`: the habits whose taps
    /// the coach may not see, when the change set them.
    case restoreFoods([CoachState.Food], usuals: [CoachState.HabitUsual], unshared: [String]? = nil)
    /// The coach state's plan parts as a plan or session action found them.
    case restorePlan(PlanUndo)
    /// The records of the coach's lists an action changed, back as it found them.
    case restoreBook(BookUndo)
    /// Food shelf documents back as an action found them, by id (`ShelfUndo`).
    case restoreShelves(ShelfUndo)
}

public struct UndoToken: Equatable, Sendable {
    public let id: String
    public let action: ActionID
    public let expires: Date
    public let summary: String
    let steps: [UndoStep]
    /// Each touched record as the action left it; nil where the action deleted it.
    let expect: [RecordRef: String?]
    /// When the change was made.
    public let made: Date
    /// The coach made it, so its receipt stays in the conversation.
    let byCoach: Bool

    init(
        id: String, action: ActionID, expires: Date, summary: String, steps: [UndoStep],
        expect: [RecordRef: String?], made: Date, byCoach: Bool = false
    ) {
        self.id = id
        self.action = action
        self.expires = expires
        self.summary = summary
        self.steps = steps
        self.expect = expect
        self.made = made
        self.byCoach = byCoach
    }

    public static func == (a: UndoToken, b: UndoToken) -> Bool {
        a.id == b.id && a.action == b.action && a.expires == b.expires && a.steps == b.steps && a.expect == b.expect
    }
}

/// The tokens this device holds. Plan tokens (each undoes only coach-state plan parts, until midnight) and what the coach
/// added are also saved through `save`, so "Changed today" and the receipts in the conversation keep their Undo over a
/// restart; the rest last as long as the app runs.
public final class UndoShelf: @unchecked Sendable {
    private let lock = NSLock()
    private var tokens: [String: UndoToken] = [:]
    private var save: (@Sendable (Data) -> Void)?

    public init() {}

    func put(_ t: UndoToken) {
        lock.withLock { tokens[t.id] = t }
        if t.isKept { saved() }
    }

    func take(_ id: String) -> UndoToken? {
        let t = lock.withLock { tokens.removeValue(forKey: id) }
        if t?.isKept == true { saved() }
        return t
    }

    public func token(_ id: String) -> UndoToken? { lock.withLock { tokens[id] } }

    /// The plan tokens still open at `now`, newest first.
    public func planTokens(now: Date = Date()) -> [UndoToken] {
        lock.withLock { tokens.values.filter { $0.isPlan && $0.expires > now } }
            .sorted { ($0.expires, $0.made) > ($1.expires, $1.made) }
    }

    /// Takes back the tokens `saved` holds that are still open at `now`, then saves through `save` from here on: after
    /// every kept token put or taken, all of them as bytes (an expired one is dropped at the next load).
    public func keepTokens(_ saved: Data?, now: Date = Date(), save: @escaping @Sendable (Data) -> Void) {
        let decoded: JSONValue? = saved.flatMap { try? JSON.decode($0) }
        let read: [UndoToken]? = decoded?.array?.compactMap { (row: JSONValue) -> UndoToken? in
            guard let object = row.object else { return nil }
            return UndoToken(json: object)
        }
        lock.withLock {
            for t in read ?? [] where t.expires > now && tokens[t.id] == nil { tokens[t.id] = t }
            self.save = save
        }
        self.saved()
    }

    private func saved() {
        let (save, kept): ((@Sendable (Data) -> Void)?, [UndoToken]) = lock.withLock {
            (self.save, tokens.values.filter(\.isKept))
        }
        let rows: [JSONValue] = kept.sorted { $0.made < $1.made }.map { JSONValue.object($0.json) }
        save?(JSON.encode(JSONValue.array(rows)))
    }
}

extension UndoToken {
    /// Every step restores coach-state plan parts.
    var isPlan: Bool {
        !steps.isEmpty && steps.allSatisfy { if case .restorePlan = $0 { true } else { false } }
    }

    var isKept: Bool { isPlan || byCoach && !steps.isEmpty && steps.allSatisfy { $0.json != nil } }

    /// Whether Undo would still take this plan change back from `state`: no later change touched its parts.
    public func stillAsLeft(_ state: CoachState) -> Bool {
        steps.allSatisfy { if case .restorePlan(let u) = $0 { u.stillAsLeft(state) } else { true } }
    }

    var json: JSONObject {
        JSONObject([
            "id": .string(id), "action": .string(action.rawValue), "expires": .int(PlanRules.ms(expires)),
            "made": .int(PlanRules.ms(made)), "summary": .string(summary),
            "expect": .array(
                expect.sorted { ($0.key.collection.rawValue, $0.key.id) < ($1.key.collection.rawValue, $1.key.id) }
                    .map { ref, print in
                        .object(
                            JSONObject([
                                "collection": .string(ref.collection.rawValue), "id": .string(ref.id),
                                "print": print.map(JSONValue.string) ?? .null,
                            ]))
                    }),
            "steps": .array(steps.compactMap(\.json)), "byCoach": .bool(byCoach),
        ])
    }

    init?(json o: JSONObject) {
        guard let id = o["id"]?.string, let action = o["action"]?.string, let expires = o["expires"]?.int,
            let made = o["made"]?.int, let summary = o["summary"]?.string, let expectRows = o["expect"]?.array,
            let kept = o["steps"]?.array
        else { return nil }
        var expect: [RecordRef: String?] = [:]
        for row in expectRows {
            guard let r = row.object, let c = r["collection"]?.string.flatMap(StoreCollection.init(rawValue:)),
                let rid = r["id"]?.string
            else { return nil }
            expect.updateValue(r["print"]?.string, forKey: RecordRef(c, rid))
        }
        let steps = kept.compactMap(UndoStep.init(json:))
        guard !steps.isEmpty, steps.count == kept.count else { return nil }
        self.init(
            id: id, action: ActionID(action), expires: Date(timeIntervalSince1970: Double(expires) / 1000),
            summary: summary, steps: steps, expect: expect, made: Date(timeIntervalSince1970: Double(made) / 1000),
            byCoach: o["byCoach"] == .bool(true))
    }
}

extension UndoStep {
    /// One key named for the step; nil for a step that holds a record as it was, which lasts as long as the app runs.
    fileprivate var json: JSONValue? {
        let (name, value): (String, JSONValue)
        switch self {
        case .restorePlan(let u): (name, value) = ("plan", .object(u.json))
        case .restoreBook(let u): (name, value) = ("book", u.json)
        case .deleteEntry(let id): (name, value) = ("entry", .string(id))
        case .deleteHabit(let id): (name, value) = ("habit", .string(id))
        case .deleteDayNote(let id): (name, value) = ("dayNote", .string(id))
        case .deleteRecord(let ref):
            (name, value) = ("record", .object(JSONObject(["collection": .string(ref.collection.rawValue), "id": .string(ref.id)])))
        case .restoreAnswer(let id, let was, let left):
            (name, value) = ("answer", .object(JSONObject(["id": .string(id), "was": was ?? .null, "left": left])))
        default: return nil
        }
        return .object(JSONObject([name: value]))
    }

    fileprivate init?(json: JSONValue) {
        guard let o = json.object else { return nil }
        if let u = o["plan"]?.object.flatMap(PlanUndo.init(json:)) {
            self = .restorePlan(u)
        } else if let u = o["book"].flatMap(BookUndo.init(json:)) {
            self = .restoreBook(u)
        } else if let id = o["entry"]?.string {
            self = .deleteEntry(id: id)
        } else if let id = o["habit"]?.string {
            self = .deleteHabit(id: id)
        } else if let id = o["dayNote"]?.string {
            self = .deleteDayNote(id: id)
        } else if let r = o["record"]?.object, let c = r["collection"]?.string.flatMap(StoreCollection.init(rawValue:)), let id = r["id"]?.string {
            self = .deleteRecord(RecordRef(c, id))
        } else if let a = o["answer"]?.object, let id = a["id"]?.string, let left = a["left"] {
            self = .restoreAnswer(id: id, was: a["was"].flatMap { $0 == .null ? nil : $0 }, left: left)
        } else {
            return nil
        }
    }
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
    public static let codes: [RefusalCode] = [.shape, .gone, .changed, .expired, .hasEntries, .notReached]

    public static func check(_ input: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        guard let t = ctx.shelf?.token(input.token) else { return [.gone] }
        if ctx.now > t.expires { return [.expired] }
        let restoresFoods = t.steps.contains { if case .restoreFoods = $0 { true } else { false } }
        let restoresAreas = t.steps.contains { if case .restoreAreas = $0 { true } else { false } }
        for (ref, expected) in t.expect {
            // The coach state's fingerprint is the foods' and the app state's the areas'; other parts are checked below.
            if ref.collection == .coachState && !restoresFoods { continue }
            if ref.collection == .appState && !restoresAreas { continue }
            let now = try await Fingerprint.current(ref, in: journal)
            if now == expected { continue }
            return [expected != nil && now == nil ? .gone : .changed]
        }
        for case .deleteHabit(let id) in t.steps where try await journal.hasEntries(habitID: id) {
            return [.hasEntries]
        }
        for case .restoreAnswer(let id, _, let left) in t.steps where try await IntakeAnswerSave.stored(id, in: journal) != left {
            return [.changed]
        }
        for case .restorePlan(let u) in t.steps where !(try await u.stillAsLeft(in: journal)) { return [.changed] }
        for case .restoreBook(let u) in t.steps where !(try await u.stillAsLeft(in: journal)) { return [.changed] }
        for case .restoreShelves(let u) in t.steps where !(try await u.stillAsLeft(in: journal)) { return [.changed] }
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
                        at: e.createdAt, content: e.content, sealer: sealer))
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
            case .restoreAnswer(let id, let was, _):
                try await IntakeAnswerSave.restore(id, was, in: journal, ctx: ctx, sealer: sealer)
            case .restoreFoods(let foods, let usuals, let unshared):
                try await FoodRules.commit(UndoAction.id, in: journal, ctx: ctx, sealer: sealer) { s in
                    s.foods = foods
                    s.usuals = usuals
                    if let unshared { s.unshared = unshared }
                }
            case .restorePlan(let u):
                try await u.restore(in: journal, ctx: ctx, sealer: sealer)
            case .restoreBook(let u):
                try await u.restore(in: journal, ctx: ctx, sealer: sealer)
            case .restoreShelves(let u):
                try await u.restore(in: journal, ctx: ctx)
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
        case .notReached: "Undoing a change to what your household shares needs a connection. Nothing was changed."
        default: nil
        }
    }
}

struct UndoGone: Error {}
