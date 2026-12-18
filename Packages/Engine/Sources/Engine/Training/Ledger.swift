import Foundation
import Store

// Closing days into the coach's ledger and reading each entry's status. Port of the frozen app's
// `lib/train/rewards/ledger_engine.dart` (closing and status only) and `lib/train/coach/rewards.dart`
// (`MissCost`, `missCostFor`, `LedgerEntry`); fixtures/known-answers/17 pins it. Medals, standing and the rewards
// report are not ported yet.

/// What a missed session costs, as the person asked in the intake, frozen on each ledger entry when it is made so
/// a later answer never re-prices it.
public enum MissCost: String, CaseIterable, Sendable {
    /// Owed, standing falls, and the week's streak breaks.
    case full
    /// As `full`, but a make-up wins the standing back.
    case light
    /// Nothing lost: no standing, nothing owed, the week judged on the rest.
    case none
}

public enum SkipKind: String, CaseIterable, Sendable { case owed, excused }

/// One intake answer, as far as the miss cost reads it.
public struct IntakeAnswer: Equatable, Sendable {
    public var choices: [String]?
    public var yes: Bool?
    public var skipped: Bool

    public init(choices: [String]? = nil, yes: Bool? = nil, skipped: Bool = false) {
        self.choices = choices
        self.yes = yes
        self.skipped = skipped
    }
}

/// `style.skip`'s two ends and `style.excuses`'s hard one, as the frozen intake bank words them.
public let skipLetGo = "Let it go, and help me get back to it"
public let skipOwe = "Make me owe it"
public let excusesCallOut = "Tell me it’s an excuse"

/// The cost the intake asks for. `style.skip` is the question about exactly this, so its two ends decide; then a
/// yes to `push.noExcuses`, or wanting excuses called out, asks to be held hard; anything else, no answer included,
/// is `light`. None of the three questions depends on another answer, so each always applies.
public func missCostFor(_ answers: [String: IntakeAnswer]) -> MissCost {
    func given(_ id: String) -> IntakeAnswer? { answers[id].flatMap { $0.skipped ? nil : $0 } }
    switch given("style.skip")?.choices?.first {
    case skipOwe: return .full
    case skipLetGo: return .none
    default: break
    }
    if given("push.noExcuses")?.yes == true { return .full }
    if given("style.excuses")?.choices?.first == excusesCallOut { return .full }
    return .light
}

/// One scheduled session, frozen when its day closed or when it was skipped. Whether it was kept is never stored:
/// it is read from the logs.
public struct LedgerEntry: Equatable, Sendable {
    public var ref: SessionRef
    /// Dropped (nil) once a done or partial log for `ref` holds its own.
    public var snapshot: SessionSnapshot?
    public var closedAt: Date
    public var skip: SkipKind?
    public var skipWhy: String?
    public var writtenOffAt: Date?
    public var writeOffWhy: String?
    /// An entry stored without one costs `full`, as every entry did before.
    public var miss: MissCost

    public init(
        ref: SessionRef, snapshot: SessionSnapshot?, closedAt: Date, skip: SkipKind? = nil, skipWhy: String? = nil,
        writtenOffAt: Date? = nil, writeOffWhy: String? = nil, miss: MissCost = .full
    ) {
        self.ref = ref
        self.snapshot = snapshot
        self.closedAt = closedAt
        self.skip = skip
        self.skipWhy = skipWhy
        self.writtenOffAt = writtenOffAt
        self.writeOffWhy = writeOffWhy
        self.miss = miss
    }

    public func toJSON() -> JSONObject {
        var o = JSONObject()
        o["ref"] = .string(ref.description)
        o.put("snapshot", snapshot?.toJSON())
        o["closedAt"] = .int(epochMs(closedAt))
        o.put("skip", skip.map { .string($0.rawValue) })
        o.put("skipWhy", skipWhy.map { .string($0) })
        o.put("writtenOffAt", writtenOffAt.map { .int(epochMs($0)) })
        o.put("writeOffWhy", writeOffWhy.map { .string($0) })
        if miss != .full { o["miss"] = .string(miss.rawValue) }
        return o
    }

    public init?(json: JSONValue?) {
        let m = CoachRead.object(json)
        guard let ref = SessionRef(parsing: m["ref"]?.string), let closedAt = instant(m["closedAt"]) else {
            return nil
        }
        let off = instant(m["writtenOffAt"])
        self.init(
            ref: ref, snapshot: SessionSnapshot(json: m["snapshot"]), closedAt: closedAt,
            skip: CoachRead.name(SkipKind.allCases, m["skip"]), skipWhy: CoachRead.text(m["skipWhy"], 200), writtenOffAt: off,
            writeOffWhy: off == nil ? nil : CoachRead.text(m["writeOffWhy"], 200),
            miss: CoachRead.name(MissCost.allCases, m["miss"]) ?? .full)
    }
}

private func epochMs(_ d: Date) -> Int64 { Int64((d.timeIntervalSince1970 * 1000).rounded(.down)) }

private func instant(_ v: JSONValue?) -> Date? {
    guard case .int(let ms)? = v, ms >= 0 else { return nil }
    return Date(timeIntervalSince1970: Double(ms) / 1000)
}

/// One session the plan placed, with the handle the request names it by.
public struct PlannedSession: Equatable, Sendable {
    public var ref: SessionRef
    public var snapshot: SessionSnapshot

    public init(ref: SessionRef, snapshot: SessionSnapshot) {
        self.ref = ref
        self.snapshot = snapshot
    }

    public func toJSON() -> JSONValue {
        .object(JSONObject(["ref": .string(ref.description), "snapshot": snapshot.toJSON()]))
    }

    public init?(json: JSONValue?) {
        let m = CoachRead.object(json)
        guard let ref = SessionRef(parsing: m["ref"]?.string), let s = SessionSnapshot(json: m["snapshot"]) else {
            return nil
        }
        self.init(ref: ref, snapshot: s)
    }
}

/// The facts of one session log that closing and status read.
public struct LogFact: Equatable, Sendable {
    /// The day it was trained: the planned day, or for a make-up the day it was made up.
    public var day: DayKey
    /// The served plan's key.
    public var key: String
    public var outcome: SessionOutcome
    public var ref: SessionRef?
    public var makesUp: SessionRef?

    public init(day: DayKey, key: String, outcome: SessionOutcome, ref: SessionRef? = nil, makesUp: SessionRef? = nil) {
        self.day = day
        self.key = key
        self.outcome = outcome
        self.ref = ref
        self.makesUp = makesUp
    }

    public var trained: Bool { outcome != .skipped }
}

/// `missed`: a closed day with nothing logged, on an entry whose `MissCost.none` means nothing is owed.
public enum EntryStatus: String, CaseIterable, Sendable { case kept, partial, excused, madeUp, writtenOff, owed, missed }

/// A key without readiness's `~easy` or `~rest` mark.
public func baseKey(_ key: String) -> String {
    key.firstIndex(of: "~").map { String(key[..<$0]) } ?? key
}

/// The logs, indexed once for status lookups.
public struct LogIndex: Sendable {
    private var byRef: [SessionRef: SessionOutcome] = [:]
    private var byDayKey: [String: SessionOutcome] = [:]
    private var makeUps: [SessionRef: LogFact] = [:]

    public init(_ logs: [LogFact]) {
        func better(_ had: SessionOutcome?, _ now: SessionOutcome) -> SessionOutcome { had == .done ? .done : now }
        for l in logs where l.trained {
            if let up = l.makesUp {
                if let had = makeUps[up], !(l.day < had.day) { continue }
                makeUps[up] = l
                continue
            }
            if let ref = l.ref {
                byRef[ref] = better(byRef[ref], l.outcome)
            } else {
                let k = "\(l.day.text)|\(baseKey(l.key))"
                byDayKey[k] = better(byDayKey[k], l.outcome)
            }
        }
    }

    /// The best trained outcome for `e`: by ref, or by day and key for logs written before refs.
    public func outcome(for e: LedgerEntry) -> SessionOutcome? {
        if let o = byRef[e.ref] { return o }
        guard let s = e.snapshot else { return nil }
        return byDayKey["\(e.ref.day.text)|\(baseKey(s.key))"]
    }

    /// The first done or partial log that makes `ref` up.
    public func makeUp(of ref: SessionRef) -> LogFact? { makeUps[ref] }
}

public func entryStatus(_ e: LedgerEntry, _ logs: LogIndex) -> EntryStatus {
    switch logs.outcome(for: e) {
    case .done: return .kept
    case .partial: return .partial
    case .skipped, nil: break
    }
    if e.skip == .excused { return .excused }
    if logs.makeUp(of: e.ref) != nil { return .madeUp }
    if e.writtenOffAt != nil { return .writtenOff }
    // A skip the coach chose to keep owed stays owed, at no cost.
    if e.miss == MissCost.none && e.skip != .owed { return .missed }
    return .owed
}

/// Closes every day from the one after `closedThrough` (or from `createdAt`, the first time) to yesterday: each
/// session `planFor` gives for a closing day that has no entry yet becomes one. Entries already in the ledger, and
/// days already closed, are never touched again, so a later edit to the plan cannot rewrite what was scheduled.
/// Each new entry carries `miss`, the cost the intake asks for now (`missCostFor`).
public func closeDays(
    ledger: [LedgerEntry], closedThrough: DayKey?, miss: MissCost, planFor: (DayKey) -> [PlannedSession], now: Date,
    createdAt: DayKey, days: DayModel
) -> (ledger: [LedgerEntry], closedThrough: DayKey?) {
    let yesterday = days.day(containing: now).adding(days: -1)
    var day = closedThrough.map { $0.adding(days: 1) } ?? createdAt
    if day > yesterday { return (ledger, closedThrough) }
    var known = Set(ledger.map(\.ref))
    var out = ledger
    while !(day > yesterday) {
        let planned = planFor(day).enumerated()
            .sorted { ($0.element.ref.ordinal, $0.offset) < ($1.element.ref.ordinal, $1.offset) }.map(\.element)
        for p in planned where known.insert(p.ref).inserted {
            out.append(LedgerEntry(ref: p.ref, snapshot: p.snapshot, closedAt: now, miss: miss))
        }
        day = day.adding(days: 1)
    }
    return (out, yesterday)
}
