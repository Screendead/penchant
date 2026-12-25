import Foundation
import Store

extension ActionArea {
    /// `training.setStartWeek`, the coach's weeks and block (`plan.setWeek`, `plan.setBlock`, `plan.recordRetest`) and
    /// the changes to one planned session (`session.move`, `.skip`, `.doToday`, `.add`, `.swapExercise`,
    /// `.adjustDose`). Each writes the coach state through the rev-checked path, and each takes back only its own
    /// parts of it.
    static var plan: ActionArea {
        var area = ActionArea.startWeek
        area.actions += [
            PlanSetWeek.self, PlanSetBlock.self, PlanRecordRetest.self, SessionMove.self, SessionSkip.self,
            SessionDoToday.self, SessionAdd.self, SessionSwapExercise.self, SessionAdjustDose.self,
        ]
        area.what += [
            (PlanSetWeek.id, "A week of the plan"), (PlanSetBlock.id, "A training block"),
            (PlanRecordRetest.id, "A re-test result"), (SessionMove.id, "Moving a session"),
            (SessionSkip.id, "Skipping a session"), (SessionDoToday.id, "Doing a session today"),
            (SessionAdd.id, "A new session"), (SessionSwapExercise.id, "Swapping an exercise"),
            (SessionAdjustDose.id, "A change to a session's step"),
        ]
        return area
    }
}

/// session_spec.dart `estimateMinutes`: a session's length as the plan shows it. Timed steps as they are, each
/// strength set 40 s of work (both sides when `perSide`; a hold's longest time) plus its rest, groups times their
/// rounds, to the nearest 5 minutes.
public func sessionMinutes(_ spec: SessionSpec, perSide: (String) -> Bool = { _ in false }) -> Int {
    func stepSeconds(_ s: StepSpec) -> Int {
        if let t = s.seconds { return t }
        var work = 40
        if let reps = s.reps, let m = reps.wholeMatch(of: /([0-9]{1,3})(?:[–-]([0-9]{1,3}))?( s)?/), m.3 != nil {
            work = Int(m.2 ?? m.1) ?? 40
        }
        if perSide(s.variant) { work *= 2 }
        return (s.sets ?? 1) * (work + (s.restSec ?? 60))
    }
    var seconds = spec.warmup.map(stepSeconds).reduce(0, +) + spec.cooldown.map(stepSeconds).reduce(0, +)
    for g in spec.groups { seconds += g.steps.map { g.rounds * stepSeconds($0) }.reduce(0, +) }
    let minutes = Int((Double(seconds) / 60).rounded())
    return ((minutes + 2) / 5) * 5
}

/// A refusal decided while changing the coach state; the runner returns its code.
struct PlanRefusal: Error { let code: RefusalCode }

/// Any JSON value, for an input field the action reads with the store's own reader (a session spec).
public struct PlanJSON: Codable, Sendable, Equatable {
    public var value: JSONValue
    public init(_ value: JSONValue) { self.value = value }

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() {
            value = .null
        } else if let b = try? c.decode(Bool.self) {
            value = .bool(b)
        } else if let i = try? c.decode(Int64.self) {
            value = .int(i)
        } else if let d = try? c.decode(Double.self) {
            value = .double(d)
        } else if let s = try? c.decode(String.self) {
            value = .string(s)
        } else if let a = try? c.decode([PlanJSON].self) {
            value = .array(a.map(\.value))
        } else {
            let o = try c.decode([String: PlanJSON].self)
            value = .object(JSONObject(entries: o.sorted { $0.key < $1.key }.map { ($0.key, $0.value.value) }))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch value {
        case .bool(let b): try c.encode(b)
        case .int(let i): try c.encode(i)
        case .double(let d): try c.encode(d)
        case .string(let s): try c.encode(s)
        case .array(let a): try c.encode(a.map(PlanJSON.init))
        case .object(let o): try c.encode(Dictionary(uniqueKeysWithValues: o.map { ($0.key, PlanJSON($0.value)) }))
        default: try c.encodeNil()
        }
    }
}

/// The frozen app's plan rules (lib/train/coach/apply.dart, functions/coach_talk.js `checkTurnAction`) and the one
/// write path for them.
enum PlanRules {
    /// coach_state.dart `maxAuthoredWeeks` and `maxMoves`.
    static let keptWeeks = 3
    static let keptMoves = 60
    static let perDay = 2
    /// How far a session can be moved, skipped or added, and a re-test given: the 13 days either side of today.
    static let aheadDays = 13
    static let maxRetestResults = 200

    static let day = Schema.string(pattern: Schema.dayPattern, refusal: .day)
    static let ref = Schema.string(pattern: "^[0-9]{4}-[0-9]{2}-[0-9]{2}/[0-9]{1,2}$", refusal: .noSession)
    static let why = Schema.string(minUTF16: 1, maxUTF16: 200)
    static let variant = Schema.string(minUTF16: 1, maxUTF16: 40, pattern: "^[a-z][a-z0-9]*(-[a-z0-9]+)*$")

    static let zone = Schema.object(
        properties: [
            ("type", .string(values: ZoneType.allCases.map(\.rawValue), refusal: .zone)),
            ("low", .integer(minimum: 0, maximum: 100, refusal: .zone)),
            ("high", .integer(minimum: 0, maximum: 100, refusal: .zone)),
        ], required: ["type", "low", "high"], refusal: .zone)

    static func range(_ most: Double) -> Schema {
        .object(
            properties: [
                ("low", .number(maximum: most, refusal: .bounds)), ("high", .number(maximum: most, refusal: .bounds)),
            ], required: [], refusal: .bounds)
    }

    static let bounds = Schema.object(
        properties: [
            ("hr", range(StepBounds.maxHrPct)), ("kg", range(StepBounds.maxKg)), ("reps", range(StepBounds.maxReps)),
        ], required: [], refusal: .bounds)

    static let step = Schema.object(
        properties: [
            ("variant", variant), ("name", .string(maxUTF16: 60)),
            ("sets", .integer(minimum: 1, maximum: 6, refusal: .dose)), ("reps", .string(minUTF16: 1, maxUTF16: 12)),
            ("restSec", .integer(minimum: 0, maximum: 600, refusal: .dose)),
            ("seconds", .integer(minimum: 10, maximum: Int64(maxStepSeconds), refusal: .dose)), ("zone", zone),
            ("cue", .string(maxUTF16: 120)), ("kg", .number(exclusiveMinimum: 0, maximum: 500, refusal: .load)),
            (
                "moves",
                .array(
                    items: .object(
                        properties: [
                            ("id", variant), ("seconds", .integer(minimum: 10, maximum: 600, refusal: .dose)),
                        ], required: ["id", "seconds"]), maxItems: maxMoves, refusal: .dose)
            ),
            ("bounds", bounds),
        ], required: ["variant"])

    static let session = Schema.object(
        properties: [
            ("kind", .string(values: SessionKind.authored.map(\.rawValue), refusal: .kind)),
            ("title", .string(minUTF16: 1, maxUTF16: 40)),
            ("warmup", .array(items: step, maxItems: 4)),
            (
                "groups",
                .array(
                    items: .object(
                        properties: [
                            ("steps", .array(items: step, maxItems: 8)),
                            ("rounds", .integer(minimum: 1, maximum: 12, refusal: .rounds)),
                        ], required: ["steps"]), maxItems: 8)
            ),
            ("cooldown", .array(items: step, maxItems: 4)),
            ("why", .string(maxUTF16: 300)),
            ("hrStop", .integer(minimum: SessionSpec.minHrStopPct, maximum: SessionSpec.maxHrStopPct, refusal: .bounds)),
        ], required: ["kind", "title", "groups"])

    // MARK: Days

    private static let aMonday = DayKey(year: 1970, month: 1, day: 5)!

    /// 0 for Monday to 6 for Sunday.
    static func weekdayIndex(_ d: DayKey) -> Int { ((aMonday.days(to: d) % 7) + 7) % 7 }
    static func monday(of d: DayKey) -> DayKey { d.adding(days: -weekdayIndex(d)) }

    static func weekday(_ d: DayKey) -> String {
        ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"][weekdayIndex(d)]
    }

    /// "21 December".
    static func date(_ d: DayKey) -> String {
        let months = [
            "January", "February", "March", "April", "May", "June", "July", "August", "September", "October",
            "November", "December",
        ]
        return "\(d.day) \(months[d.month - 1])"
    }

    /// "today", "tomorrow", "Saturday" within the week ahead, else "Monday 4 January".
    static func when(_ d: DayKey, ctx: ActionContext) -> String {
        let ahead = ctx.today.days(to: d)
        if ahead == 0 { return "today" }
        if ahead == 1 { return "tomorrow" }
        if ahead > 1 && ahead < 7 { return weekday(d) }
        return "\(weekday(d)) \(date(d))"
    }

    static func midnight(_ ctx: ActionContext) -> Date {
        let start = ctx.calendar.startOfDay(for: ctx.now)
        return ctx.calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86400)
    }

    static func ms(_ d: Date) -> Int64 { Int64((d.timeIntervalSince1970 * 1000).rounded()) }

    static func past(_ d: DayKey, ctx: ActionContext) -> Bool { d < ctx.today }
    static func tooFar(_ d: DayKey, ctx: ActionContext) -> Bool { ctx.today.days(to: d) > aheadDays }

    static func parse(_ s: String) throws(PlanRefusal) -> (SessionRef, DayKey) {
        guard let ref = SessionRef.parse(.string(s)), let day = DayKey(parsing: ref.day) else {
            throw PlanRefusal(code: .noSession)
        }
        return (ref, day)
    }

    // MARK: The coach's weeks

    static func week(for day: DayKey, in weeks: [CoachState.AuthoredWeek]) -> Int? {
        weeks.firstIndex { w in
            guard let start = DayKey(parsing: w.weekStart) else { return false }
            let offset = start.days(to: day)
            return offset >= 0 && offset < 7
        }
    }

    /// The table's sessions of the week starting `monday`, as the coach's.
    static func tableWeek(_ monday: DayKey, ctx: ActionContext) -> [CoachState.PlannedSession] {
        (0..<7).flatMap { ctx.tableSessions(monday.adding(days: $0)) }
    }

    /// `s` with the week holding `day` copied from the table, unless the coach already wrote it.
    static func materialise(_ s: inout CoachState, _ day: DayKey, ctx: ActionContext) {
        if week(for: day, in: s.weeks) != nil { return }
        let monday = monday(of: day)
        withWeek(&s, CoachState.AuthoredWeek.new(weekStart: monday.text, sessions: tableWeek(monday, ctx: ctx), setAtMs: 0))
    }

    static func withWeek(_ s: inout CoachState, _ week: CoachState.AuthoredWeek) {
        let weeks = (s.weeks.filter { $0.weekStart != week.weekStart } + [week]).sorted { $0.weekStart < $1.weekStart }
        s.weeks = Array(weeks.suffix(keptWeeks))
    }

    static func find(_ s: CoachState, _ ref: SessionRef) -> CoachState.PlannedSession? {
        for w in s.weeks { if let p = w.sessions.first(where: { $0.ref == ref }) { return p } }
        return nil
    }

    static func without(_ s: inout CoachState, _ ref: SessionRef) {
        for i in s.weeks.indices { s.weeks[i].sessions.removeAll { $0.ref == ref } }
    }

    static func sessions(on day: DayKey, in s: CoachState) -> [CoachState.PlannedSession] {
        week(for: day, in: s.weeks).map { s.weeks[$0].sessions.filter { $0.ref.day == day.text } } ?? []
    }

    /// The highest ordinal `day` has had in the plan or the ledger, so a new one is never a reused handle.
    static func highestOrdinal(_ s: CoachState, _ day: DayKey, also: [CoachState.PlannedSession] = []) -> Int {
        var refs = s.weeks.flatMap { $0.sessions.map(\.ref) } + also.map(\.ref) + s.ledger.map(\.ref)
        refs += s.moves.flatMap { [$0.from, $0.to] }
        return refs.filter { $0.day == day.text }.map(\.ordinal).max() ?? 0
    }

    /// The planned session `ref` names, with its week copied from the table first.
    static func planned(_ s: inout CoachState, _ ref: SessionRef, _ day: DayKey, ctx: ActionContext) throws(PlanRefusal)
        -> CoachState.PlannedSession
    {
        materialise(&s, day, ctx: ctx)
        guard let p = find(s, ref) else { throw PlanRefusal(code: .noSession) }
        return p
    }

    /// `snapshot` on `day` under a fresh ordinal, refused past two a day. The day's week is copied from the table
    /// first.
    @discardableResult
    static func place(_ s: inout CoachState, _ snapshot: SessionSnapshot, on day: DayKey, ctx: ActionContext)
        throws(PlanRefusal) -> SessionRef
    {
        materialise(&s, day, ctx: ctx)
        if sessions(on: day, in: s).count >= perDay { throw PlanRefusal(code: .perDay) }
        let ref = SessionRef(day: day.text, ordinal: highestOrdinal(s, day) + 1)
        guard let i = week(for: day, in: s.weeks) else { throw PlanRefusal(code: .noSession) }
        s.weeks[i].sessions.append(CoachState.PlannedSession.new(ref: ref, snapshot: snapshot))
        return ref
    }

    /// Takes `ref` off its day and puts it on `to`, recording the move.
    static func move(_ s: inout CoachState, _ ref: SessionRef, _ from: DayKey, to: DayKey, ctx: ActionContext)
        throws(PlanRefusal) -> String
    {
        let p = try planned(&s, ref, from, ctx: ctx)
        materialise(&s, to, ctx: ctx)
        if sessions(on: to, in: s).count >= perDay { throw PlanRefusal(code: .perDay) }
        without(&s, ref)
        let moved = try place(&s, p.snapshot, on: to, ctx: ctx)
        s.moves = Array((s.moves + [CoachState.MoveRecord.new(from: ref, to: moved, atMs: ms(ctx.now))]).suffix(keptMoves))
        return p.snapshot.spec.title
    }

    // MARK: Sessions against the menu

    static func minutes(_ spec: SessionSpec, ctx: ActionContext) -> Int {
        sessionMinutes(spec) { ctx.planMenu?($0)?.perSide == true }
    }

    /// session_spec.dart `checkSession`, as far as this build's menu says: a part that did not read, a step off the
    /// menu or without its doses, a strength step in a cardio session, a load the kit cannot make, a length outside
    /// 5 to 240 minutes. `loadAt`: the only step held to the kit's loads; nil holds every step.
    static func check(_ spec: SessionSpec, ctx: ActionContext, loadAt: Int? = nil) -> RefusalCode? {
        let steps = spec.steps
        if steps.count > SessionSpec.maxSteps { return .dose }
        if spec.unread != nil { return .bounds }
        for (i, s) in steps.enumerated() {
            switch s.unread {
            case "load": return .load
            case "bounds": return .bounds
            case "moves": return .dose
            default: break
            }
            if let menu = ctx.planMenu {
                guard let item = menu(s.variant) else { return .offMenu }
                if item.strength && spec.kind != .strength { return .kind }
                if item.strength ? (s.sets == nil || s.reps == nil) : s.seconds == nil { return .dose }
                if let b = s.bounds, !item.strength, b.kg != nil || b.reps != nil { return .bounds }
            }
            if let kg = s.kg, loadAt == nil || loadAt == i, !ctx.kitMakes(s.variant, kg) { return .load }
        }
        let m = minutes(spec, ctx: ctx)
        return m < 5 || m > 240 ? .dose : nil
    }

    /// A coach's session placed under `ref`, its names filled in from the menu.
    static func placed(_ spec: SessionSpec, _ ref: SessionRef, ctx: ActionContext) -> CoachState.PlannedSession {
        CoachState.PlannedSession.new(ref: ref, snapshot: snapshot(spec, key: key(ref), ctx: ctx))
    }

    static func key(_ ref: SessionRef) -> String { "c-" + ref.day.replacingOccurrences(of: "-", with: "") + "-\(ref.ordinal)" }

    static func snapshot(_ spec: SessionSpec, key: String, ctx: ActionContext) -> SessionSnapshot {
        func named(_ s: StepSpec) -> StepSpec {
            var x = s
            if let name = ctx.planMenu?(s.variant)?.name { x.name = name }
            return x
        }
        var filled = spec
        filled.warmup = spec.warmup.map(named)
        filled.groups = spec.groups.map { GroupSpec(steps: $0.steps.map(named), rounds: $0.rounds) }
        filled.cooldown = spec.cooldown.map(named)
        return SessionSnapshot(key: key, spec: filled, minutes: minutes(spec, ctx: ctx))
    }

    /// `p` with `spec` in place of its session.
    static func replace(_ s: inout CoachState, _ p: CoachState.PlannedSession, _ spec: SessionSpec, ctx: ActionContext) {
        let next = SessionSnapshot(key: p.snapshot.key, spec: spec, minutes: minutes(spec, ctx: ctx))
        for i in s.weeks.indices {
            for j in s.weeks[i].sessions.indices where s.weeks[i].sessions[j].ref == p.ref {
                s.weeks[i].sessions[j].snapshot = next
            }
        }
    }

    // MARK: The write

    static func state(in journal: Journal) async throws -> CoachState { try await journal.coachState()?.state ?? CoachState() }

    /// The refusal `change` meets on the stored state, without writing.
    static func dryRun(in journal: Journal, _ change: (inout CoachState) throws(PlanRefusal) -> Void) async throws
        -> [RefusalCode]
    {
        let copy = try await journal.coachState()
        if let copy, !copy.state.writable { return [.locked] }
        var s = copy?.state ?? CoachState()
        do throws(PlanRefusal) { try change(&s) } catch { return [error.code] }
        return []
    }

    /// What `change` says it did on the stored state, without writing; nil when it would be refused.
    static func preview<T>(in journal: Journal, _ change: (inout CoachState) throws(PlanRefusal) -> T) async throws -> T? {
        var s = try await state(in: journal)
        return try? change(&s)
    }

    /// `rewrite`, and what of the plan to take back.
    static func commit(
        _ action: ActionID, in journal: Journal, ctx: ActionContext, sealer: Sealer,
        _ change: (inout CoachState) throws(PlanRefusal) -> Void
    ) async throws -> PlanUndo {
        let (before, after) = try await rewrite(action, in: journal, ctx: ctx, sealer: sealer, change)
        return PlanUndo(before: before, after: after)
    }

    /// Rewrites the stored state with `change` while its `rev` is still the one read; when another device wrote in
    /// between, reads again and decides again, once. Returns the state as it was and as it is.
    static func rewrite(
        _ action: ActionID, in journal: Journal, ctx: ActionContext, sealer: Sealer,
        _ change: (inout CoachState) throws(PlanRefusal) -> Void
    ) async throws -> (before: CoachState, after: CoachState) {
        for attempt in 0..<2 {
            let copy = try await journal.coachState()
            var before = CoachState()
            var after = CoachState()
            var refused: PlanRefusal?
            let plaintext: Data
            do {
                plaintext = try CoachState.rewrite(copy?.plaintext ?? Data("{}".utf8)) { s in
                    before = s
                    do throws(PlanRefusal) { try change(&s) } catch { refused = error }
                    after = s
                }
            } catch let r as CoachState.Refusal {
                throw r == .readOnly ? WriteRefusal.locked : WriteRefusal.tooLarge
            }
            if let refused { throw refused }
            let write = try Writes.coachState(
                uid: ctx.person, plaintext: plaintext, rev: (copy?.rev ?? 0) + 1, createdAt: ctx.now, sealer: sealer)
            do {
                try await journal.applyCoachState(write, basedOn: copy?.rev, action: action.rawValue)
                return (before, after)
            } catch CoachStateWriteError.stale where attempt == 0 {
                continue
            }
        }
        throw CoachStateWriteError.stale
    }

    /// Commits `change` and returns the change with Undo; `untilMidnight` ends Undo at midnight (a change to the
    /// plan), else the policy's window.
    static func run(
        _ action: ActionID, in journal: Journal, ctx: ActionContext, sealer: Sealer, untilMidnight: Bool = true,
        _ change: (inout CoachState) throws(PlanRefusal) -> Void
    ) async throws -> Change {
        let undo = try await commit(action, in: journal, ctx: ctx, sealer: sealer, change)
        var c = Change(writes: [], refs: [RecordRef(.coachState, ctx.person)], undo: [.restorePlan(undo)])
        if untilMidnight { c.undoUntil = midnight(ctx) }
        return c
    }

    static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .past: "That day has gone."
        case .tooFar: "That's more than two weeks away."
        case .sameDay: "It's already on that day."
        case .perDay: "That day already has two sessions."
        case .noSession: "That session isn't in your plan any more."
        case .weekStart: "Pick this week or next, from its Monday."
        case .day: "That day isn't in the week."
        case .offMenu: "That exercise isn't one Penchant can show you with your kit."
        case .kind: "That doesn't fit this kind of session."
        case .same: "That's the same exercise."
        case .notInSession: "That exercise isn't in this session."
        case .noStep: "That step isn't in this session."
        case .rounds: "A warm-up step has no rounds."
        case .dose: "Those sets, reps or times are out of range."
        case .zone: "That effort range doesn't read."
        case .load: "Your kit can't make that weight."
        case .bounds: "Those limits don't read."
        case .phases: "The phases don't add up to the block's weeks."
        case .noRetest: "That re-test isn't in your block."
        case .alreadyGiven: "That re-test already has a result."
        case .future: "That day hasn't come yet."
        case .expired: "That's more than two weeks ago."
        case .logged: "You've already done that session."
        case .running: "Finish the session you're doing first."
        case .locked: "A newer version of Penchant wrote your plan. Update Penchant to change it."
        case .long: "Your plan is full."
        case .amount: "That number is out of range."
        case .shape: "That isn't a change Penchant can make to your plan."
        default: nil
        }
    }
}

/// What a plan or session action changed in the coach state, to take back only that: each authored week as it
/// was, the moves, ledger entries and re-test results it added, the entries it took out, and the block as it was if it
/// set one.
public struct PlanUndo: Equatable, Sendable {
    let weeks: [String: CoachState.AuthoredWeek?]
    let moves: [CoachState.MoveRecord]
    let ledger: [String]
    let lifted: [LedgerEntry]
    let block: CoachState.TrainingBlock?
    let blockChanged: Bool
    let retests: [String]
    /// The touched parts as the action left them.
    let print: String

    init(before: CoachState, after: CoachState) {
        var weeks: [String: CoachState.AuthoredWeek?] = [:]
        for start in Set(before.weeks.map(\.weekStart) + after.weeks.map(\.weekStart)) {
            let was = before.weeks.first { $0.weekStart == start }
            if was != after.weeks.first(where: { $0.weekStart == start }) { weeks[start] = .some(was) }
        }
        self.weeks = weeks
        moves = after.moves.filter { !before.moves.contains($0) }
        let oldRefs = Set(before.ledger.map { "\($0.ref)" })
        ledger = after.ledger.map { "\($0.ref)" }.filter { !oldRefs.contains($0) }
        lifted = before.ledger.filter { e in !after.ledger.contains { $0.ref == e.ref } }
        block = before.block
        blockChanged = before.block != after.block
        let oldTests = Set(before.retestResults.map(\.retest))
        retests = after.retestResults.map(\.retest).filter { !oldTests.contains($0) }
        print = after.planPrint(weeks: Set(weeks.keys), refs: Set(ledger))
    }

    func stillAsLeft(in journal: Journal) async throws -> Bool {
        stillAsLeft(try await PlanRules.state(in: journal))
    }

    func stillAsLeft(_ state: CoachState) -> Bool {
        state.planPrint(weeks: Set(weeks.keys), refs: Set(ledger)) == print
    }

    func restore(in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws {
        _ = try await PlanRules.commit(UndoAction.id, in: journal, ctx: ctx, sealer: sealer) { s in
            for (start, was) in weeks {
                s.weeks.removeAll { $0.weekStart == start }
                if let was { s.weeks.append(was) }
            }
            s.weeks.sort { $0.weekStart < $1.weekStart }
            s.moves.removeAll { moves.contains($0) }
            s.ledger.removeAll { ledger.contains("\($0.ref)") }
            s.ledger += lifted.filter { e in !s.ledger.contains { $0.ref == e.ref } }
            if blockChanged { s.block = block }
            s.retestResults.removeAll { retests.contains($0.retest) }
        }
    }
}

extension PlanUndo {
    /// The weeks, moves and block ride in a coach state, so they keep the stored JSON's own shape.
    var json: JSONObject {
        var carrier = CoachState()
        carrier.weeks = weeks.values.compactMap { $0 }.sorted { $0.weekStart < $1.weekStart }
        carrier.moves = moves
        carrier.ledger = lifted
        carrier.block = block
        return JSONObject([
            "state": .object(carrier.json), "weekStarts": .array(weeks.keys.sorted().map(JSONValue.string)),
            "ledger": .array(ledger.map(JSONValue.string)), "blockChanged": .bool(blockChanged),
            "retests": .array(retests.map(JSONValue.string)), "print": .string(print),
        ])
    }

    init?(json o: JSONObject) {
        guard let state = o["state"], let starts = o["weekStarts"]?.array, let ledger = o["ledger"]?.array,
            let blockChanged = o["blockChanged"]?.bool, let retests = o["retests"]?.array,
            let print = o["print"]?.string
        else { return nil }
        let carrier = CoachState.read(state)
        var weeks: [String: CoachState.AuthoredWeek?] = [:]
        for start in starts.compactMap(\.string) {
            weeks[start] = .some(carrier.weeks.first { $0.weekStart == start })
        }
        self.weeks = weeks
        moves = carrier.moves
        self.ledger = ledger.compactMap(\.string)
        lifted = carrier.ledger
        block = carrier.block
        self.blockChanged = blockChanged
        self.retests = retests.compactMap(\.string)
        self.print = print
    }
}

// MARK: - plan.setWeek

/// `plan.setWeek` (alias `set_week`): the coach's sessions for this week or next, from today on. Past days, and
/// today's sessions already logged, stay as they were.
public enum PlanSetWeek: Action {
    public struct Placed: Codable, Sendable, Equatable {
        public var day: String
        public var session: PlanJSON
        public init(day: String, session: PlanJSON) {
            self.day = day
            self.session = session
        }
    }

    public struct Input: Codable, Sendable, Equatable {
        public var weekStart: String
        public var sessions: [Placed]
        public var why: String
        public init(weekStart: String, sessions: [Placed], why: String) {
            self.weekStart = weekStart
            self.sessions = sessions
            self.why = why
        }
    }

    public static let id = ActionID("plan.setWeek")
    public static let policy = ApplyPolicy.confirm(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("training.plan"), .coach]
    public static let schema = Schema.object(
        properties: [
            ("weekStart", .string(pattern: Schema.dayPattern, refusal: .weekStart)),
            (
                "sessions",
                .array(
                    items: .object(
                        properties: [("day", PlanRules.day), ("session", PlanRules.session)], required: ["day", "session"]),
                    maxItems: 14)
            ),
            ("why", .string(minUTF16: 1, maxUTF16: 400)),
        ], required: ["weekStart", "sessions", "why"])
    public static let codes: [RefusalCode] = [
        .shape, .weekStart, .day, .past, .perDay, .offMenu, .kind, .dose, .zone, .load, .bounds, .rounds, .locked, .long,
        .amount,
    ]

    static func change(_ i: Input, _ s: inout CoachState, ctx: ActionContext) throws(PlanRefusal) {
        guard let start = DayKey(parsing: i.weekStart), PlanRules.weekdayIndex(start) == 0 else {
            throw PlanRefusal(code: .weekStart)
        }
        let ahead = PlanRules.monday(of: ctx.today).days(to: start)
        if ahead != 0 && ahead != 7 { throw PlanRefusal(code: .weekStart) }
        var given: [(DayKey, SessionSpec)] = []
        var count: [DayKey: Int] = [:]
        for p in i.sessions {
            guard let day = DayKey(parsing: p.day) else { throw PlanRefusal(code: .day) }
            let offset = start.days(to: day)
            if offset < 0 || offset > 6 { throw PlanRefusal(code: .day) }
            if PlanRules.past(day, ctx: ctx) { throw PlanRefusal(code: .past) }
            count[day, default: 0] += 1
            if count[day]! > PlanRules.perDay { throw PlanRefusal(code: .perDay) }
            guard let spec = SessionSpec.read(p.session.value) else { throw PlanRefusal(code: .shape) }
            if let code = PlanRules.check(spec, ctx: ctx) { throw PlanRefusal(code: code) }
            given.append((day, spec))
        }
        let base = PlanRules.week(for: start, in: s.weeks).map { s.weeks[$0].sessions } ?? PlanRules.tableWeek(start, ctx: ctx)
        let logged = ctx.loggedRefs()
        let kept = base.filter { p in
            guard let d = DayKey(parsing: p.ref.day) else { return false }
            return d < ctx.today || (d == ctx.today && logged.contains("\(p.ref)"))
        }
        var next: [DayKey: Int] = [:]
        var placed: [CoachState.PlannedSession] = []
        for (day, spec) in given {
            let n = next[day] ?? PlanRules.highestOrdinal(s, day, also: base) + 1
            next[day] = n + 1
            placed.append(PlanRules.placed(spec, SessionRef(day: day.text, ordinal: n), ctx: ctx))
        }
        for day in Set(placed.map(\.ref.day)) where (kept + placed).filter({ $0.ref.day == day }).count > PlanRules.perDay {
            throw PlanRefusal(code: .perDay)
        }
        let sessions = (kept + placed).enumerated()
            .sorted { ($0.element.ref.day, $0.offset) < ($1.element.ref.day, $1.offset) }.map(\.element)
        PlanRules.withWeek(
            &s,
            CoachState.AuthoredWeek.new(
                weekStart: start.text, sessions: sessions, setAtMs: PlanRules.ms(ctx.now),
                why: String(i.why.trimmingCharacters(in: .whitespacesAndNewlines).prefix(400))))
        // A session skipped before its day goes with the days this rewrites, so nothing is owed for it.
        s.ledger.removeAll { e in
            guard e.skip != nil, let day = DayKey(parsing: e.ref.day) else { return false }
            return day > ctx.today && (0..<7).contains(start.days(to: day)) && !logged.contains("\(e.ref)")
        }
    }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        try await PlanRules.dryRun(in: journal) { s throws(PlanRefusal) in try change(i, &s, ctx: ctx) }
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        try await PlanRules.run(id, in: journal, ctx: ctx, sealer: sealer) { s throws(PlanRefusal) in
            try change(i, &s, ctx: ctx)
        }
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        let n = i.sessions.count
        let week = DayKey(parsing: i.weekStart).map { "the week of \(PlanRules.date($0))" } ?? "the week"
        return n == 1 ? "1 session set for \(week)." : "\(n) sessions set for \(week)."
    }

    public static func words(_ code: RefusalCode) -> String? { PlanRules.words(code) }
}

// MARK: - plan.setBlock

/// `plan.setBlock` (alias `set_block`): an 8 to 12 week block of phases and dated re-tests, in place of any block.
public enum PlanSetBlock: Action {
    public struct Phase: Codable, Sendable, Equatable {
        public var weeks: Int64
        public var name: String
        public var focus: String
        public init(weeks: Int64, name: String, focus: String) {
            self.weeks = weeks
            self.name = name
            self.focus = focus
        }
    }

    public struct Retest: Codable, Sendable, Equatable {
        public var day: String
        public var title: String
        public var measure: String
        public init(day: String, title: String, measure: String) {
            self.day = day
            self.title = title
            self.measure = measure
        }
    }

    public struct Input: Codable, Sendable, Equatable {
        public var start: String
        public var weeks: Int64
        public var goal: String
        public var phases: [Phase]
        public var retests: [Retest]?
        public var why: String
        public init(start: String, weeks: Int64, goal: String, phases: [Phase], retests: [Retest]? = nil, why: String) {
            self.start = start
            self.weeks = weeks
            self.goal = goal
            self.phases = phases
            self.retests = retests
            self.why = why
        }
    }

    public static let id = ActionID("plan.setBlock")
    public static let policy = ApplyPolicy.confirm(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("training.plan"), .coach]
    public static let schema = Schema.object(
        properties: [
            ("start", .string(pattern: Schema.dayPattern, refusal: .weekStart)),
            ("weeks", .integer(minimum: 8, maximum: 12, refusal: .phases)),
            ("goal", .string(minUTF16: 1, maxUTF16: 200)),
            (
                "phases",
                .array(
                    items: .object(
                        properties: [
                            ("weeks", .integer(minimum: 1, maximum: 12, refusal: .phases)),
                            ("name", .string(minUTF16: 1, maxUTF16: 40)), ("focus", .string(minUTF16: 1, maxUTF16: 200)),
                        ], required: ["weeks", "name", "focus"]), maxItems: 6, refusal: .phases)
            ),
            (
                "retests",
                .array(
                    items: .object(
                        properties: [
                            ("day", PlanRules.day), ("title", .string(minUTF16: 1, maxUTF16: 40)),
                            ("measure", .string(values: ["minutes", "reps", "kg", "km"])),
                        ], required: ["day", "title", "measure"]), maxItems: 8)
            ),
            ("why", .string(minUTF16: 1, maxUTF16: 400)),
        ], required: ["start", "weeks", "goal", "phases", "why"])
    public static let codes: [RefusalCode] = [.shape, .weekStart, .phases, .day, .past, .locked, .long, .amount]

    static func change(_ i: Input, _ s: inout CoachState, ctx: ActionContext) throws(PlanRefusal) {
        guard let start = DayKey(parsing: i.start), PlanRules.weekdayIndex(start) == 0 else {
            throw PlanRefusal(code: .weekStart)
        }
        let ahead = PlanRules.monday(of: ctx.today).days(to: start)
        if ahead != 0 && ahead != 7 { throw PlanRefusal(code: .weekStart) }
        if i.phases.isEmpty || i.phases.reduce(0, { $0 + $1.weeks }) != i.weeks { throw PlanRefusal(code: .phases) }
        var tests: [CoachState.Retest] = []
        for (n, t) in (i.retests ?? []).enumerated() {
            guard let day = DayKey(parsing: t.day), let measure = CoachState.RetestMeasure(rawValue: t.measure) else {
                throw PlanRefusal(code: .shape)
            }
            let offset = start.days(to: day)
            if offset < 0 || offset >= Int(i.weeks) * 7 { throw PlanRefusal(code: .day) }
            if PlanRules.past(day, ctx: ctx) { throw PlanRefusal(code: .past) }
            tests.append(CoachState.Retest.new(id: "t\(s.nextRetest + Int64(n))", day: day.text, title: t.title, measure: measure))
        }
        s.block = CoachState.TrainingBlock.new(
            start: start.text, weeks: i.weeks, goal: i.goal,
            phases: i.phases.map { CoachState.BlockPhase.new(weeks: $0.weeks, name: $0.name, focus: $0.focus) },
            retests: tests, setAtMs: PlanRules.ms(ctx.now))
        s.nextRetest += Int64(tests.count)
    }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        try await PlanRules.dryRun(in: journal) { s throws(PlanRefusal) in try change(i, &s, ctx: ctx) }
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        try await PlanRules.run(id, in: journal, ctx: ctx, sealer: sealer, untilMidnight: false) { s throws(PlanRefusal) in
            try change(i, &s, ctx: ctx)
        }
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        let from = DayKey(parsing: i.start).map { " from Monday \(PlanRules.date($0))" } ?? ""
        return "A \(i.weeks)-week block\(from): \(i.goal.trimmingCharacters(in: .whitespacesAndNewlines))."
    }

    public static func words(_ code: RefusalCode) -> String? {
        code == .past ? "A re-test can't be on a day that has gone." : PlanRules.words(code)
    }
}

// MARK: - plan.recordRetest

/// `plan.recordRetest` (alias `record_retest`): a re-test's result, once.
public enum PlanRecordRetest: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var retest: String
        public var day: String
        public var value: Double
        public init(retest: String, day: String, value: Double) {
            self.retest = retest
            self.day = day
            self.value = value
        }
    }

    public static let id = ActionID("plan.recordRetest")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.need("retestDue"), .route("training.plan"), .coach]
    public static let schema = Schema.object(
        properties: [
            ("retest", .string(pattern: "^t[0-9]{1,6}$", refusal: .noRetest)), ("day", PlanRules.day),
            ("value", .number(maximum: 100_000, refusal: .amount)),
        ], required: ["retest", "day", "value"])
    public static let codes: [RefusalCode] = [
        .shape, .noRetest, .alreadyGiven, .future, .expired, .day, .amount, .locked, .long,
    ]

    static func change(_ i: Input, _ s: inout CoachState, ctx: ActionContext) throws(PlanRefusal) -> String {
        guard let day = DayKey(parsing: i.day) else { throw PlanRefusal(code: .day) }
        if day > ctx.today { throw PlanRefusal(code: .future) }
        if day.days(to: ctx.today) > PlanRules.aheadDays { throw PlanRefusal(code: .expired) }
        if !i.value.isFinite || i.value < 0 { throw PlanRefusal(code: .amount) }
        guard let test = s.block?.retests.first(where: { $0.id == i.retest }) else { throw PlanRefusal(code: .noRetest) }
        if s.retestResults.contains(where: { $0.retest == i.retest }) { throw PlanRefusal(code: .alreadyGiven) }
        if s.retestResults.count >= PlanRules.maxRetestResults { throw PlanRefusal(code: .long) }
        s.retestResults.append(
            CoachState.RetestResult.new(
                retest: i.retest, title: test.title, measure: test.measure, day: day.text, value: i.value,
                atMs: PlanRules.ms(ctx.now)))
        return "\(test.title), \(value(i.value, test.measure))"
    }

    /// retest.dart `retestValueWords`.
    static func value(_ v: Double, _ m: CoachState.RetestMeasure) -> String {
        let n = v == v.rounded() ? "\(Int64(v))" : String(format: "%.1f", v)
        switch m {
        case .minutes: return "\(n) min"
        case .reps: return v == 1 ? "1 rep" : "\(n) reps"
        case .kg: return "\(n) kg"
        case .km: return "\(n) km"
        }
    }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        try await PlanRules.dryRun(in: journal) { s throws(PlanRefusal) in _ = try change(i, &s, ctx: ctx) }
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        try await PlanRules.run(id, in: journal, ctx: ctx, sealer: sealer, untilMidnight: false) { s throws(PlanRefusal) in
            _ = try change(i, &s, ctx: ctx)
        }
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        let said = try await PlanRules.preview(in: journal) { s throws(PlanRefusal) in try change(i, &s, ctx: ctx) }
        return said.map { "Recorded: \($0)." } ?? "Re-test recorded."
    }

    public static func words(_ code: RefusalCode) -> String? { PlanRules.words(code) }
}

// MARK: - session.move

/// `session.move` (alias `move_session`): one planned session to another of the next two weeks' days.
public enum SessionMove: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var session: String
        public var to: String
        public init(session: String, to: String) {
            self.session = session
            self.to = to
        }
    }

    public static let id = ActionID("session.move")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("training.plan"), .coach]
    public static let schema = Schema.object(
        properties: [("session", PlanRules.ref), ("to", PlanRules.day)], required: ["session", "to"])
    public static let codes: [RefusalCode] = [
        .shape, .noSession, .day, .past, .tooFar, .sameDay, .perDay, .logged, .locked, .long, .amount,
    ]

    static func change(_ i: Input, _ s: inout CoachState, ctx: ActionContext) throws(PlanRefusal) -> String {
        let (ref, from) = try PlanRules.parse(i.session)
        guard let to = DayKey(parsing: i.to) else { throw PlanRefusal(code: .day) }
        if PlanRules.past(from, ctx: ctx) || PlanRules.past(to, ctx: ctx) { throw PlanRefusal(code: .past) }
        if PlanRules.tooFar(to, ctx: ctx) { throw PlanRefusal(code: .tooFar) }
        if from == to { throw PlanRefusal(code: .sameDay) }
        if ctx.loggedRefs().contains(i.session) { throw PlanRefusal(code: .logged) }
        let title = try PlanRules.move(&s, ref, from, to: to, ctx: ctx)
        return "Moved \(title) to \(PlanRules.when(to, ctx: ctx))."
    }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        try await PlanRules.dryRun(in: journal) { s throws(PlanRefusal) in _ = try change(i, &s, ctx: ctx) }
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        try await PlanRules.run(id, in: journal, ctx: ctx, sealer: sealer) { s throws(PlanRefusal) in
            _ = try change(i, &s, ctx: ctx)
        }
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        try await PlanRules.preview(in: journal) { s throws(PlanRefusal) in try change(i, &s, ctx: ctx) } ?? "Moved."
    }

    public static func words(_ code: RefusalCode) -> String? { PlanRules.words(code) }
}

// MARK: - session.skip

/// `session.skip` (alias `skip_session`): a session off the plan, owed until made up or written off, or excused.
public enum SessionSkip: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var session: String
        public var owed: Bool
        public var why: String
        public init(session: String, owed: Bool, why: String) {
            self.session = session
            self.owed = owed
            self.why = why
        }
    }

    public static let id = ActionID("session.skip")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("training.plan"), .need("todaysSession"), .coach]
    public static let schema = Schema.object(
        properties: [("session", PlanRules.ref), ("owed", .boolean), ("why", PlanRules.why)],
        required: ["session", "owed", "why"])
    public static let codes: [RefusalCode] = [.shape, .noSession, .past, .tooFar, .logged, .locked, .long, .amount]

    static func change(_ i: Input, _ s: inout CoachState, ctx: ActionContext) throws(PlanRefusal) -> String {
        let (ref, day) = try PlanRules.parse(i.session)
        if PlanRules.past(day, ctx: ctx) { throw PlanRefusal(code: .past) }
        if PlanRules.tooFar(day, ctx: ctx) { throw PlanRefusal(code: .tooFar) }
        if ctx.loggedRefs().contains(i.session) { throw PlanRefusal(code: .logged) }
        let p = try PlanRules.planned(&s, ref, day, ctx: ctx)
        PlanRules.without(&s, ref)
        s.ledger.append(
            LedgerEntry(
                ref: ref, snapshot: p.snapshot, closedAtMs: PlanRules.ms(ctx.now), skip: i.owed ? .owed : .excused,
                skipWhy: String(i.why.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200)), miss: ctx.missCost))
        let title = p.snapshot.spec.title
        let when = PlanRules.when(day, ctx: ctx)
        return i.owed ? "Skipped \(title) \(when). You owe it." : "Skipped \(title) \(when)."
    }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        try await PlanRules.dryRun(in: journal) { s throws(PlanRefusal) in _ = try change(i, &s, ctx: ctx) }
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        try await PlanRules.run(id, in: journal, ctx: ctx, sealer: sealer) { s throws(PlanRefusal) in
            _ = try change(i, &s, ctx: ctx)
        }
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        try await PlanRules.preview(in: journal) { s throws(PlanRefusal) in try change(i, &s, ctx: ctx) } ?? "Skipped."
    }

    public static func words(_ code: RefusalCode) -> String? { PlanRules.words(code) }
}

// MARK: - session.doToday

/// `session.doToday`: a session from another day put on today, so its log is filed under today. A past day's
/// session already closed into the ledger is made up instead (`owed.makeUp`).
public enum SessionDoToday: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var session: String
        public init(session: String) { self.session = session }
    }

    public static let id = ActionID("session.doToday")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("training.plan"), .coach]
    public static let schema = Schema.object(properties: [("session", PlanRules.ref)], required: ["session"])
    public static let codes: [RefusalCode] = [
        .shape, .noSession, .sameDay, .past, .tooFar, .perDay, .logged, .running, .locked, .long, .amount,
    ]

    static func change(_ i: Input, _ s: inout CoachState, ctx: ActionContext) throws(PlanRefusal) -> String {
        let (ref, from) = try PlanRules.parse(i.session)
        if from == ctx.today { throw PlanRefusal(code: .sameDay) }
        if ctx.loggedRefs().contains(i.session) { throw PlanRefusal(code: .logged) }
        if ctx.runningRef() != nil { throw PlanRefusal(code: .running) }
        if PlanRules.tooFar(from, ctx: ctx) || from.days(to: ctx.today) > PlanRules.aheadDays {
            throw PlanRefusal(code: .tooFar)
        }
        let closed = s.closedThrough.flatMap { DayKey(parsing: $0) }.map { from <= $0 } ?? false
        if from < ctx.today && (closed || s.ledger.contains { $0.ref == ref }) { throw PlanRefusal(code: .past) }
        let title = try PlanRules.move(&s, ref, from, to: ctx.today, ctx: ctx)
        return "\(title) is on today."
    }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        try await PlanRules.dryRun(in: journal) { s throws(PlanRefusal) in _ = try change(i, &s, ctx: ctx) }
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        try await PlanRules.run(id, in: journal, ctx: ctx, sealer: sealer) { s throws(PlanRefusal) in
            _ = try change(i, &s, ctx: ctx)
        }
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        try await PlanRules.preview(in: journal) { s throws(PlanRefusal) in try change(i, &s, ctx: ctx) } ?? "On today."
    }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .past: "That day has closed. Make it up from what you owe."
        case .sameDay: "It's already on today."
        case .perDay: "Today already has two sessions."
        default: PlanRules.words(code)
        }
    }
}

// MARK: - session.add

/// `session.add`: one session on a day, with or without a training plan: a quick session (a walk, a run, a
/// stretch) for some minutes, or one strength exercise the kit allows at the programme's dose. It is kept in the
/// coach's week holding that day, and never takes the plan over.
public enum SessionAdd: Action {
    /// The quick sessions: menu id, title and kind.
    public static let activities: [(id: String, title: String, kind: SessionKind)] = [
        ("walk", "Walk", .walk), ("brisk-walk", "Brisk walk", .walk), ("mobility", "Stretch", .walk),
        ("run", "Run", .easy), ("cycle", "Ride", .easy), ("row-erg", "Row", .easy),
        ("elliptical", "Cross-trainer", .easy), ("stairs", "Stairs", .easy),
    ]

    public struct Input: Codable, Sendable, Equatable {
        public var day: String
        /// One of `activities`' ids, or a strength menu id.
        public var activity: String
        /// A quick session's length; a strength exercise's comes from its sets.
        public var minutes: Int64?
        public init(day: String, activity: String, minutes: Int64? = nil) {
            self.day = day
            self.activity = activity
            self.minutes = minutes
        }
    }

    public static let id = ActionID("session.add")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("training.plan"), .coach]
    public static let schema = Schema.object(
        properties: [
            ("day", PlanRules.day),
            ("activity", .string(minUTF16: 1, maxUTF16: 40, pattern: "^[a-z][a-z0-9]*(-[a-z0-9]+)*$", refusal: .offMenu)),
            ("minutes", .integer(minimum: 5, maximum: 240, refusal: .dose)),
        ], required: ["day", "activity"])
    public static let codes: [RefusalCode] = [
        .shape, .day, .past, .tooFar, .perDay, .offMenu, .dose, .locked, .long, .amount,
    ]

    static func spec(_ i: Input, ctx: ActionContext) throws(PlanRefusal) -> SessionSpec {
        if let a = activities.first(where: { $0.id == i.activity }) {
            guard let minutes = i.minutes, (5...240).contains(minutes) else { throw PlanRefusal(code: .dose) }
            return SessionSpec(
                kind: a.kind, title: a.title,
                groups: [GroupSpec(steps: [StepSpec(variant: a.id, name: a.title, seconds: Int(minutes) * 60)])])
        }
        guard let spec = ctx.strengthSession?(i.activity) else { throw PlanRefusal(code: .offMenu) }
        if let code = PlanRules.check(spec, ctx: ctx) { throw PlanRefusal(code: code) }
        return spec
    }

    static func change(_ i: Input, _ s: inout CoachState, ctx: ActionContext) throws(PlanRefusal) -> String {
        guard let day = DayKey(parsing: i.day) else { throw PlanRefusal(code: .day) }
        if PlanRules.past(day, ctx: ctx) { throw PlanRefusal(code: .past) }
        if PlanRules.tooFar(day, ctx: ctx) { throw PlanRefusal(code: .tooFar) }
        let spec = try spec(i, ctx: ctx)
        PlanRules.materialise(&s, day, ctx: ctx)
        let ref = SessionRef(day: day.text, ordinal: PlanRules.highestOrdinal(s, day) + 1)
        let snapshot = PlanRules.snapshot(spec, key: PlanRules.key(ref), ctx: ctx)
        try PlanRules.place(&s, snapshot, on: day, ctx: ctx)
        return "\(spec.title), \(snapshot.minutes) min, \(PlanRules.when(day, ctx: ctx))."
    }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        try await PlanRules.dryRun(in: journal) { s throws(PlanRefusal) in _ = try change(i, &s, ctx: ctx) }
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        try await PlanRules.run(id, in: journal, ctx: ctx, sealer: sealer) { s throws(PlanRefusal) in
            _ = try change(i, &s, ctx: ctx)
        }
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        let said = try await PlanRules.preview(in: journal) { s throws(PlanRefusal) in try change(i, &s, ctx: ctx) }
        return said.map { "Added: \($0)" } ?? "Session added."
    }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .offMenu: "That isn't a session Penchant can add with your kit."
        case .dose: "Pick 5 to 240 minutes."
        default: PlanRules.words(code)
        }
    }
}

// MARK: - session.swapExercise

/// `session.swapExercise` (alias `swap_exercise`): one exercise for another of its class in a planned session,
/// keeping the doses; a load limit goes with the old exercise.
public enum SessionSwapExercise: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var session: String
        public var from: String
        public var to: String
        public init(session: String, from: String, to: String) {
            self.session = session
            self.from = from
            self.to = to
        }
    }

    public static let id = ActionID("session.swapExercise")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("sessionPreview"), .coach]
    public static let schema = Schema.object(
        properties: [("session", PlanRules.ref), ("from", PlanRules.variant), ("to", PlanRules.variant)],
        required: ["session", "from", "to"])
    public static let codes: [RefusalCode] = [
        .shape, .noSession, .past, .offMenu, .kind, .same, .notInSession, .dose, .load, .bounds, .logged, .locked,
        .long, .amount,
    ]

    static func change(_ i: Input, _ s: inout CoachState, ctx: ActionContext) throws(PlanRefusal) -> String {
        let (ref, day) = try PlanRules.parse(i.session)
        if PlanRules.past(day, ctx: ctx) { throw PlanRefusal(code: .past) }
        if let menu = ctx.planMenu {
            guard let item = menu(i.to) else { throw PlanRefusal(code: .offMenu) }
            // As the frozen app: strength for strength. A page offers only what works the same muscles; a sore knee needs
            // something that does not.
            if let was = menu(i.from), was.strength != item.strength { throw PlanRefusal(code: .kind) }
        }
        if i.from == i.to { throw PlanRefusal(code: .same) }
        if ctx.loggedRefs().contains(i.session) { throw PlanRefusal(code: .logged) }
        let p = try PlanRules.planned(&s, ref, day, ctx: ctx)
        let spec = p.snapshot.spec
        guard let old = spec.steps.first(where: { $0.variant == i.from }) else { throw PlanRefusal(code: .notInSession) }
        let name = ctx.planMenu?(i.to)?.name
        func swapped(_ x: StepSpec) -> StepSpec {
            guard x.variant == i.from else { return x }
            var b = x.bounds
            b?.kg = nil
            if b?.hr == nil && b?.reps == nil { b = nil }
            return StepSpec(
                variant: i.to, name: name, sets: x.sets, reps: x.reps, restSec: x.restSec, seconds: x.seconds,
                zone: x.zone, moves: x.moves, bounds: b)
        }
        var changed = spec
        changed.warmup = spec.warmup.map(swapped)
        changed.groups = spec.groups.map { GroupSpec(steps: $0.steps.map(swapped), rounds: $0.rounds) }
        changed.cooldown = spec.cooldown.map(swapped)
        if let code = PlanRules.check(changed, ctx: ctx, loadAt: -1) { throw PlanRefusal(code: code) }
        PlanRules.replace(&s, p, changed, ctx: ctx)
        let was = old.name ?? ctx.planMenu?(i.from)?.name ?? i.from
        return "Swapped \(was) for \(name ?? i.to) in \(spec.title)."
    }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        try await PlanRules.dryRun(in: journal) { s throws(PlanRefusal) in _ = try change(i, &s, ctx: ctx) }
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        try await PlanRules.run(id, in: journal, ctx: ctx, sealer: sealer) { s throws(PlanRefusal) in
            _ = try change(i, &s, ctx: ctx)
        }
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        try await PlanRules.preview(in: journal) { s throws(PlanRefusal) in try change(i, &s, ctx: ctx) } ?? "Swapped."
    }

    public static func words(_ code: RefusalCode) -> String? {
        code == .kind ? "Swap strength for strength, or cardio for cardio." : PlanRules.words(code)
    }
}

// MARK: - session.adjustDose

/// `session.adjustDose` (alias `adjust_dose`): new doses for one step of a planned session, by its number counted
/// from 0 over warm-up, groups and cool-down; `rounds` sets the step's group's. Each range `bounds` names replaces
/// the step's, the others kept.
public enum SessionAdjustDose: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var session: String
        public var step: Int64
        public var sets: Int64?
        public var reps: String?
        public var kg: Double?
        public var restSec: Int64?
        public var seconds: Int64?
        public var zone: PlanJSON?
        public var bounds: PlanJSON?
        public var rounds: Int64?
        public init(
            session: String, step: Int64, sets: Int64? = nil, reps: String? = nil, kg: Double? = nil,
            restSec: Int64? = nil, seconds: Int64? = nil, zone: PlanJSON? = nil, bounds: PlanJSON? = nil,
            rounds: Int64? = nil
        ) {
            self.session = session
            self.step = step
            self.sets = sets
            self.reps = reps
            self.kg = kg
            self.restSec = restSec
            self.seconds = seconds
            self.zone = zone
            self.bounds = bounds
            self.rounds = rounds
        }
    }

    public static let id = ActionID("session.adjustDose")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("sessionPreview"), .coach]
    public static let schema = Schema.object(
        properties: [
            ("session", PlanRules.ref),
            ("step", .integer(minimum: 0, maximum: Int64(SessionSpec.maxSteps - 1), refusal: .noStep)),
            ("sets", .integer(minimum: 1, maximum: 6, refusal: .dose)),
            ("reps", .string(minUTF16: 1, maxUTF16: 12, refusal: .dose)),
            ("kg", .number(exclusiveMinimum: 0, maximum: 500, refusal: .load)),
            ("restSec", .integer(minimum: 0, maximum: 600, refusal: .dose)),
            ("seconds", .integer(minimum: 10, maximum: Int64(maxStepSeconds), refusal: .dose)),
            ("zone", PlanRules.zone), ("bounds", PlanRules.bounds),
            ("rounds", .integer(minimum: 1, maximum: 12, refusal: .rounds)),
        ], required: ["session", "step"])
    public static let codes: [RefusalCode] = [
        .shape, .noSession, .past, .noStep, .rounds, .dose, .zone, .load, .bounds, .offMenu, .kind, .logged, .locked,
        .long, .amount,
    ]

    /// session_spec.dart `movesFor`: the moves stretched or squeezed to `seconds`, each keeping its share; empty
    /// when a move would leave 10 to 600 seconds, so the step becomes one move.
    static func moves(_ moves: [MoveSpec], _ seconds: Int) -> [MoveSpec] {
        let was = moves.reduce(0) { $0 + $1.seconds }
        if moves.isEmpty || was == seconds { return moves }
        var next = moves.map { $0.seconds * seconds / was }
        var longest = 0
        for k in next.indices where next[k] > next[longest] { longest = k }
        next[longest] += seconds - next.reduce(0, +)
        if next.contains(where: { $0 < 10 || $0 > 600 }) { return [] }
        return zip(moves, next).map { MoveSpec(id: $0.id, seconds: $1) }
    }

    /// loads.dart `stepKgIn`: 0.5 to 500 with at most two decimals.
    static func stepKg(_ n: Double) -> Double? {
        guard n.isFinite, n >= 0.5, n <= 500, abs(n * 100 - (n * 100).rounded()) <= 1e-6 else { return nil }
        return (n * 100).rounded() / 100
    }

    static func change(_ i: Input, _ s: inout CoachState, ctx: ActionContext) throws(PlanRefusal) -> String {
        let (ref, day) = try PlanRules.parse(i.session)
        if PlanRules.past(day, ctx: ctx) { throw PlanRefusal(code: .past) }
        if ctx.loggedRefs().contains(i.session) { throw PlanRefusal(code: .logged) }
        let given: [Bool] = [
            i.sets != nil, i.reps != nil, i.kg != nil, i.restSec != nil, i.seconds != nil, i.zone != nil,
            i.bounds != nil, i.rounds != nil,
        ]
        if !given.contains(true) { throw PlanRefusal(code: .shape) }
        if let reps = i.reps, !repsInBounds(reps) { throw PlanRefusal(code: .dose) }
        var zone: Zone?
        if let z = i.zone {
            guard let read = Zone.read(z.value) else { throw PlanRefusal(code: .zone) }
            zone = read
        }
        var bounds: StepBounds?
        if let b = i.bounds {
            guard let read = StepBounds.read(b.value) else { throw PlanRefusal(code: .bounds) }
            bounds = read
        }
        var kg: Double?
        if let k = i.kg {
            guard let read = stepKg(k) else { throw PlanRefusal(code: .load) }
            kg = read
        }
        let p = try PlanRules.planned(&s, ref, day, ctx: ctx)
        let spec = p.snapshot.spec
        let at = Int(i.step)
        if at >= spec.steps.count { throw PlanRefusal(code: .noStep) }
        if i.rounds != nil && at < spec.warmup.count { throw PlanRefusal(code: .rounds) }
        func adjusted(_ x: StepSpec) -> StepSpec {
            var y = x
            if let v = i.sets { y.sets = Int(v) }
            if let v = i.reps { y.reps = v }
            if let v = i.restSec { y.restSec = Int(v) }
            if let v = i.seconds {
                y.seconds = Int(v)
                y.moves = moves(x.moves, Int(v))
            }
            if let zone { y.zone = zone }
            if let kg { y.kg = kg }
            if let b = bounds {
                y.bounds = StepBounds(hr: b.hr ?? x.bounds?.hr, kg: b.kg ?? x.bounds?.kg, reps: b.reps ?? x.bounds?.reps)
            }
            return y
        }
        var changed = spec
        var index = 0
        changed.warmup = spec.warmup.map { x in
            defer { index += 1 }
            return index == at ? adjusted(x) : x
        }
        changed.groups = spec.groups.map { g in
            var holds = false
            let steps = g.steps.map { x in
                defer { index += 1 }
                if index == at { holds = true }
                return index == at ? adjusted(x) : x
            }
            return GroupSpec(steps: steps, rounds: holds ? Int(i.rounds ?? Int64(g.rounds)) : g.rounds)
        }
        changed.cooldown = spec.cooldown.map { x in
            defer { index += 1 }
            return index == at ? adjusted(x) : x
        }
        if let code = PlanRules.check(changed, ctx: ctx, loadAt: i.kg == nil ? -1 : at) { throw PlanRefusal(code: code) }
        PlanRules.replace(&s, p, changed, ctx: ctx)
        let step = changed.steps[at]
        return "Changed \(step.name ?? ctx.planMenu?(step.variant)?.name ?? "a step") in \(spec.title)."
    }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        try await PlanRules.dryRun(in: journal) { s throws(PlanRefusal) in _ = try change(i, &s, ctx: ctx) }
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        try await PlanRules.run(id, in: journal, ctx: ctx, sealer: sealer) { s throws(PlanRefusal) in
            _ = try change(i, &s, ctx: ctx)
        }
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        try await PlanRules.preview(in: journal) { s throws(PlanRefusal) in try change(i, &s, ctx: ctx) } ?? "Changed."
    }

    public static func words(_ code: RefusalCode) -> String? { PlanRules.words(code) }
}
