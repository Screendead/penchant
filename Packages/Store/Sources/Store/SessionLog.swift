import Foundation

// `trainingSessions/{id}`, ported from SessionLogContent in lib/data/training.dart, with its parts: SetLog,
// StepMark and SessionHeart (lib/train/model.dart), SessionFeedback (lib/train/feedback.dart) and BreachRecord
// (lib/train/bounds.dart). Field envelope under the journal key. Then the ledger entry (lib/train/coach/rewards.dart),
// which keeps a snapshot inside `coachState`.

public enum SessionOutcome: String, CaseIterable, Sendable { case done, partial, skipped }

/// How the person felt: straight after, and the next morning.
public enum Felt: String, CaseIterable, Sendable { case good, fine, drained, worse }

/// Dart's `DateTime` range: `readWrittenAt` throws past it, so such a value reads here as absent.
private let maxDartMs: Int64 = 8_640_000_000_000_000

/// `readWrittenAt`: any int, negative included.
func writtenAtMs(_ v: JSONValue?) -> Int64? {
    guard case .int(let ms)? = v, (-maxDartMs...maxDartMs).contains(ms) else { return nil }
    return ms
}

/// The highest step index a log names (`maxSessionSteps` less one).
let maxStepIndex: Int64 = 19

/// One set as done: a strength set's reps and load, or a hold's seconds. `step` indexes `SessionSpec.steps`.
public struct SetLog: Equatable, Sendable {
    public static let maxPerLog = 24

    public var step: Int
    public var reps: Int?
    /// Always kilograms.
    public var kg: Double?
    public var seconds: Int?

    public init(step: Int, reps: Int? = nil, kg: Double? = nil, seconds: Int? = nil) {
        self.step = step
        self.reps = reps
        self.kg = kg
        self.seconds = seconds
    }

    public var json: JSONObject {
        var o = JSONObject(["step": .int(Int64(step))])
        if let reps { o["reps"] = .int(Int64(reps)) }
        if let kg { o["kg"] = .double((kg * 100).rounded() / 100) }
        if let seconds { o["seconds"] = .int(Int64(seconds)) }
        return o
    }

    /// nil when the step will not read or the set holds nothing.
    public static func read(_ v: JSONValue) -> SetLog? {
        guard let o = v.object, let step = CoachRead.int(o["step"], 0, maxStepIndex) else { return nil }
        let kg = o["kg"]?.number.flatMap { $0.isFinite && $0 >= 0 && $0 <= 1000 ? $0 : nil }
        let s = SetLog(
            step: Int(step), reps: CoachRead.int(o["reps"], 0, 500).map(Int.init), kg: kg,
            seconds: CoachRead.int(o["seconds"], 1, 3600).map(Int.init))
        return s.reps == nil && s.seconds == nil ? nil : s
    }
}

/// What a session was doing from `atSec` seconds after its start: the step at `step`, or with `rest` the rest
/// that followed it.
public struct StepMark: Equatable, Sendable {
    public static let maxPerLog = 80

    public var step: Int
    public var atSec: Int
    public var rest: Bool

    public init(step: Int, atSec: Int, rest: Bool = false) {
        self.step = step
        self.atSec = atSec
        self.rest = rest
    }

    /// The log's `tl`: for each mark its step (plus 100 for a rest) and its seconds, one flat list.
    public static func stored(_ marks: [StepMark]) -> [JSONValue] {
        marks.prefix(maxPerLog).filter { $0.step >= 0 && $0.step <= 19 && $0.atSec >= 0 && $0.atSec <= 86400 }
            .flatMap { [JSONValue.int(Int64($0.rest ? $0.step + 100 : $0.step)), .int(Int64($0.atSec))] }
    }

    /// A pair that will not read is left out.
    public static func read(_ v: JSONValue?) -> [StepMark] {
        guard let a = v?.array else { return [] }
        var out = [StepMark]()
        var i = 0
        while i + 1 < a.count && out.count < maxPerLog {
            defer { i += 2 }
            guard let at = CoachRead.int(a[i + 1], 0, 86400),
                let step = CoachRead.int(a[i], 0, maxStepIndex) ?? CoachRead.int(a[i], 100, 100 + maxStepIndex)
            else { continue }
            out.append(StepMark(step: Int(step % 100), atSec: Int(at), rest: step >= 100))
        }
        return out
    }
}

/// A session's heart rate from its Health workout: minutes against each step's heart-rate target, and the beats
/// per minute.
public struct SessionHeart: Equatable, Sendable {
    public var minutes: Int
    public var avgBpm: Int
    public var maxBpm: Int
    public var below: Int
    public var within: Int
    public var above: Int

    public init(minutes: Int, avgBpm: Int, maxBpm: Int, below: Int = 0, within: Int = 0, above: Int = 0) {
        self.minutes = minutes
        self.avgBpm = avgBpm
        self.maxBpm = maxBpm
        self.below = below
        self.within = within
        self.above = above
    }

    public var targeted: Int { below + within + above }

    public var json: JSONObject {
        var o = JSONObject(["m": .int(Int64(minutes)), "a": .int(Int64(avgBpm)), "x": .int(Int64(maxBpm))])
        if targeted > 0 {
            o["b"] = .int(Int64(below))
            o["i"] = .int(Int64(within))
            o["o"] = .int(Int64(above))
        }
        return o
    }

    public static func read(_ v: JSONValue?) -> SessionHeart? {
        let m = CoachRead.map(v)
        guard let minutes = CoachRead.int(m["m"], 1, 600), let avg = CoachRead.int(m["a"], 30, 250),
            let max = CoachRead.int(m["x"], 30, 250), max >= avg
        else { return nil }
        let below = CoachRead.int(m["b"], 0, 600) ?? 0
        let within = CoachRead.int(m["i"], 0, 600) ?? 0
        let above = CoachRead.int(m["o"], 0, 600) ?? 0
        guard below + within + above <= minutes else { return nil }
        return SessionHeart(
            minutes: Int(minutes), avgBpm: Int(avg), maxBpm: Int(max), below: Int(below), within: Int(within),
            above: Int(above))
    }
}

/// How the session's load felt as a whole.
public enum LoadFeel: String, CaseIterable, Sendable { case easy, right, hard }
/// How one step felt.
public enum StepFeel: String, CaseIterable, Sendable { case easy, right, hard, pain }
public enum PainArea: String, CaseIterable, Sendable {
    case neck, shoulder, elbow, wrist, upperBack, lowerBack, hip, knee, ankle, foot
}
public enum Blocker: String, CaseIterable, Sendable {
    case time, energy, sleep, stress, kit, space, motivation, soreness, illness, weather
}
/// What the person wants of the next session.
public enum NextWish: String, CaseIterable, Sendable { case more, same, less }

/// How the step at `step` in `SessionSpec.steps` felt.
public struct StepFeedback: Equatable, Sendable {
    public var step: Int
    public var feel: StepFeel

    public init(step: Int, feel: StepFeel) {
        self.step = step
        self.feel = feel
    }
}

/// What the person says about a session once it is over; every part optional.
public struct SessionFeedback: Equatable, Sendable {
    public static let maxSteps = 12
    public static let maxPain = 6
    public static let maxBlockers = 6

    /// 1 (hated it) to 5 (loved it).
    public var enjoy: Int?
    public var load: LoadFeel?
    public var steps: [StepFeedback]
    /// As read: a repeat stays here and is dropped on write, as Dart's `toSet`.
    public var pain: [PainArea]
    public var blockers: [Blocker]
    public var next: NextWish?

    public init(
        enjoy: Int? = nil, load: LoadFeel? = nil, steps: [StepFeedback] = [], pain: [PainArea] = [],
        blockers: [Blocker] = [], next: NextWish? = nil
    ) {
        self.enjoy = enjoy
        self.load = load
        self.steps = steps
        self.pain = pain
        self.blockers = blockers
        self.next = next
    }

    public var isEmpty: Bool {
        enjoy == nil && load == nil && steps.isEmpty && pain.isEmpty && blockers.isEmpty && next == nil
    }

    private static func distinct<T: Hashable>(_ xs: [T], _ max: Int) -> [T] {
        var seen = Set<T>()
        return Array(xs.filter { seen.insert($0).inserted }.prefix(max))
    }

    /// The log's `fb`: one-letter keys, a step as `[index, feel]`.
    public var stored: JSONObject {
        var o = JSONObject()
        if let enjoy { o["e"] = .int(Int64(Swift.min(Swift.max(enjoy, 1), 5))) }
        if let load { o["l"] = .string(load.rawValue) }
        if !steps.isEmpty {
            o["s"] = .array(
                steps.filter { $0.step >= 0 && $0.step <= 19 }.prefix(Self.maxSteps).map {
                    .array([.int(Int64($0.step)), .string($0.feel.rawValue)])
                })
        }
        if !pain.isEmpty { o["p"] = .array(Self.distinct(pain, Self.maxPain).map { .string($0.rawValue) }) }
        if !blockers.isEmpty {
            o["b"] = .array(Self.distinct(blockers, Self.maxBlockers).map { .string($0.rawValue) })
        }
        if let next { o["n"] = .string(next.rawValue) }
        return o
    }

    /// A part that will not read is absent; nil when nothing reads.
    public static func read(_ v: JSONValue?) -> SessionFeedback? {
        let m = CoachRead.map(v)
        let f = SessionFeedback(
            enjoy: CoachRead.int(m["e"], 1, 5).map(Int.init), load: Read.named(m["l"]),
            steps: CoachRead.listOf(m["s"], max: maxSteps) { raw in
                guard let a = raw.array, a.count == 2, let step = CoachRead.int(a[0], 0, maxStepIndex),
                    let feel: StepFeel = Read.named(a[1])
                else { return nil }
                return StepFeedback(step: Int(step), feel: feel)
            },
            pain: CoachRead.listOf(m["p"], max: maxPain) { Read.named($0) },
            blockers: CoachRead.listOf(m["b"], max: maxBlockers) { Read.named($0) }, next: Read.named(m["n"]))
        return f.isEmpty ? nil : f
    }
}

/// Which bound broke, and on which side; the raw value is the name the request and a log carry.
public enum BreachKind: String, CaseIterable, Sendable {
    case hrHigh = "hr_high", hrLow = "hr_low", hrStop = "hr_stop", kgHigh = "kg_high", kgLow = "kg_low"
    case repsHigh = "reps_high", repsLow = "reps_low"
}

/// What is done about a breach: the coach's `decide`, or the device's own default for the kind.
public enum BreachVerdict: String, CaseIterable, Sendable {
    case carryOn = "carry_on", rest, ease, push, skip, cooldown, end
}

/// Who decided.
public enum BreachBy: String, CaseIterable, Sendable { case coach, device }

/// A breach as a log keeps it.
public struct BreachRecord: Equatable, Sendable {
    public static let maxPerLog = 8

    public var kind: BreachKind
    public var step: Int
    /// The measured value, two decimal places.
    public var value: Double
    public var verdict: BreachVerdict
    public var by: BreachBy

    public init(kind: BreachKind, step: Int, value: Double, verdict: BreachVerdict, by: BreachBy) {
        self.kind = kind
        self.step = step
        self.value = value
        self.verdict = verdict
        self.by = by
    }

    /// `withValue` false leaves the measured value out.
    public func json(withValue: Bool = true) -> JSONObject {
        var o = JSONObject(["kind": .string(kind.rawValue), "step": .int(Int64(step))])
        if withValue { o["value"] = dartNum(value) }
        o["verdict"] = .string(verdict.rawValue)
        o["by"] = .string(by.rawValue)
        return o
    }

    public static func read(_ v: JSONValue) -> BreachRecord? {
        let m = CoachRead.map(v)
        guard let kind: BreachKind = Read.named(m["kind"]), let step = CoachRead.int(m["step"], 0, maxStepIndex),
            let verdict: BreachVerdict = Read.named(m["verdict"]), let by: BreachBy = Read.named(m["by"]),
            let value = m["value"]?.number, value.isFinite, value >= 0, value <= 1000
        else { return nil }
        return BreachRecord(kind: kind, step: Int(step), value: dartOut(value), verdict: verdict, by: by)
    }
}

/// A logged session: what was planned, what happened, how it felt; with the two fields only the stored content
/// carries, the time zone it was logged in and when the next-day answer came.
public struct SessionLog: Equatable, Sendable {
    public static let collection = "trainingSessions"
    /// The most the sealed content may encode to; the rules refuse more.
    public static let maxContentBytes = 4000
    public static let minEffort: Int64 = 6
    public static let maxEffort: Int64 = 20
    static let keys: Set<String> = [
        "sessionKey", "plannedFor", "outcome", "loggedAt", "effort", "feltAfter", "feltNextDay", "feltNextDayAt",
        "note", "zone", "served", "ref", "makesUp", "results", "hr", "fb", "br", "t0", "tl",
    ]

    public var id: String
    public var sessionKey: String
    /// The local day it was planned for, `yyyy-MM-dd`.
    public var plannedFor: String
    public var outcome: SessionOutcome
    public var loggedAtMs: Int64?
    /// Borg 6 to 20.
    public var effort: Int?
    public var feltAfter: Felt?
    public var feltNextDay: Felt?
    public var feltNextDayAtMs: Int64?
    /// As written, untrimmed; never blank.
    public var note: String?
    /// The device's IANA time zone when it was logged.
    public var zone: String?
    /// The session as it was served; absent on logs from before snapshots.
    public var served: SessionSnapshot?
    /// The coach's handle for the scheduled session, kept as stored once it parses as a `SessionRef`.
    public var ref: String?
    /// The ref of the owed session this one makes up.
    public var makesUp: String?
    public var results: [SetLog]
    public var heart: SessionHeart?
    public var feedback: SessionFeedback?
    public var breaches: [BreachRecord]
    /// When Start was tapped in the player.
    public var startedAtMs: Int64?
    public var timeline: [StepMark]
    /// Keys this build does not know, as stored. Dart drops them; `json` leaves them out.
    public var rest: JSONObject

    public init(
        id: String, sessionKey: String, plannedFor: String, outcome: SessionOutcome, loggedAtMs: Int64? = nil,
        effort: Int? = nil, feltAfter: Felt? = nil, feltNextDay: Felt? = nil, feltNextDayAtMs: Int64? = nil,
        note: String? = nil, zone: String? = nil, served: SessionSnapshot? = nil, ref: String? = nil,
        makesUp: String? = nil, results: [SetLog] = [], heart: SessionHeart? = nil, feedback: SessionFeedback? = nil,
        breaches: [BreachRecord] = [], startedAtMs: Int64? = nil, timeline: [StepMark] = [], rest: JSONObject = JSONObject()
    ) {
        self.id = id
        self.sessionKey = sessionKey
        self.plannedFor = plannedFor
        self.outcome = outcome
        self.loggedAtMs = loggedAtMs
        self.effort = effort
        self.feltAfter = feltAfter
        self.feltNextDay = feltNextDay
        self.feltNextDayAtMs = feltNextDayAtMs
        self.note = note
        self.zone = zone
        self.served = served
        self.ref = ref
        self.makesUp = makesUp
        self.results = results
        self.heart = heart
        self.feedback = feedback
        self.breaches = breaches
        self.startedAtMs = startedAtMs
        self.timeline = timeline
        self.rest = rest
    }

    /// A movement snack: not a session of the plan.
    public var isSnack: Bool { sessionKey == "snack" || sessionKey.hasPrefix("snack-") }

    /// nil when the session's key, day or outcome will not read; any other bad value reads as absent.
    public static func read(id: String, _ c: JSONObject) -> SessionLog? {
        guard let key = c["sessionKey"]?.string, !key.isEmpty, let plannedFor = validDayKey(c["plannedFor"]),
            let outcome: SessionOutcome = Read.named(c["outcome"])
        else { return nil }
        func ref(_ v: JSONValue?) -> String? { SessionRef.parse(v) == nil ? nil : v?.string }
        return SessionLog(
            id: id, sessionKey: key, plannedFor: plannedFor, outcome: outcome, loggedAtMs: writtenAtMs(c["loggedAt"]),
            effort: CoachRead.int(c["effort"], minEffort, maxEffort).map(Int.init), feltAfter: Read.named(c["feltAfter"]),
            feltNextDay: Read.named(c["feltNextDay"]), feltNextDayAtMs: writtenAtMs(c["feltNextDayAt"]),
            note: c["note"]?.string.flatMap { DartText.trim($0).isEmpty ? nil : $0 },
            zone: c["zone"]?.string.flatMap { $0.isEmpty ? nil : $0 }, served: SessionSnapshot.read(c["served"]),
            ref: ref(c["ref"]), makesUp: ref(c["makesUp"]),
            // Dart takes the first 24 and 8 elements before dropping those that will not read.
            results: (c["results"]?.array ?? []).prefix(SetLog.maxPerLog).compactMap(SetLog.read),
            heart: SessionHeart.read(c["hr"]), feedback: SessionFeedback.read(c["fb"]),
            breaches: (c["br"]?.array ?? []).prefix(BreachRecord.maxPerLog).compactMap(BreachRecord.read),
            startedAtMs: writtenAtMs(c["t0"]), timeline: StepMark.read(c["tl"]), rest: unknownKeys(c, keys))
    }

    /// Dart's `toMap` before fitting: every field present, the snapshot without its steps' bounds.
    private var whole: JSONObject {
        var o = JSONObject([
            "sessionKey": .string(sessionKey), "plannedFor": .string(plannedFor), "outcome": .string(outcome.rawValue),
        ])
        if let loggedAtMs { o["loggedAt"] = .int(loggedAtMs) }
        if let effort { o["effort"] = .int(Int64(effort)) }
        if let feltAfter { o["feltAfter"] = .string(feltAfter.rawValue) }
        if let feltNextDay { o["feltNextDay"] = .string(feltNextDay.rawValue) }
        if let feltNextDayAtMs { o["feltNextDayAt"] = .int(feltNextDayAtMs) }
        if let note { o["note"] = .string(note) }
        if let zone { o["zone"] = .string(zone) }
        if let served { o["served"] = .object(served.forLog.json) }
        if let ref { o["ref"] = .string(ref) }
        if let makesUp { o["makesUp"] = .string(makesUp) }
        if !results.isEmpty { o["results"] = .array(results.prefix(SetLog.maxPerLog).map { .object($0.json) }) }
        if let heart { o["hr"] = .object(heart.json) }
        if let feedback, !feedback.isEmpty { o["fb"] = .object(feedback.stored) }
        if !breaches.isEmpty { o["br"] = .array(breaches.prefix(BreachRecord.maxPerLog).map { .object($0.json()) }) }
        if let startedAtMs { o["t0"] = .int(startedAtMs) }
        if !timeline.isEmpty { o["tl"] = .array(StepMark.stored(timeline)) }
        return o
    }

    private static func bytes(_ o: JSONObject) -> Int { JSON.encode(o).count }
    private static func fits(_ o: JSONObject) -> Bool { bytes(o) <= maxContentBytes }

    /// The sealed content, fitted to `maxContentBytes` as Dart's `toMap`: past it the timeline goes, then the
    /// breaches, then the snapshot's cues, its step names, its why and its steps' moves, then the note is cut; a log
    /// still too long loses its steps' planned loads, then their zones, then their rests.
    public var json: JSONObject {
        var m = whole
        let drops: [(inout JSONObject) -> Void] = [
            { $0["t0"] = nil; $0["tl"] = nil },
            { $0["br"] = nil },
            { Self.dropStepKey(&$0, "cue") },
            { Self.dropStepKey(&$0, "name") },
            { Self.editSpec(&$0) { $0["why"] = nil } },
            { Self.dropStepKey(&$0, "moves") },
            { cutNote(&$0) },
            { Self.dropStepKey(&$0, "kg") },
            { Self.dropStepKey(&$0, "zone") },
            { Self.dropStepKey(&$0, "restSec") },
        ]
        for drop in drops {
            if Self.fits(m) { break }
            drop(&m)
        }
        return m
    }

    /// The note cut to what fits on a UTF-8 character boundary; removed when nothing does.
    private func cutNote(_ m: inout JSONObject) {
        guard let note else { return }
        let noteBytes = Array(note.utf8)
        var keep = noteBytes.count
        while !Self.fits(m) {
            keep -= Self.bytes(m) - Self.maxContentBytes
            while keep > 0 && noteBytes[keep] & 0xC0 == 0x80 { keep -= 1 }
            if keep <= 0 {
                m["note"] = nil
                return
            }
            m["note"] = .string(String(decoding: noteBytes[..<keep], as: UTF8.self))
        }
    }

    private static func editSpec(_ m: inout JSONObject, _ edit: (inout JSONObject) -> Void) {
        guard var served = m["served"]?.object, var spec = served["spec"]?.object else { return }
        edit(&spec)
        served["spec"] = .object(spec)
        m["served"] = .object(served)
    }

    private static func dropStepKey(_ m: inout JSONObject, _ key: String) {
        func drop(_ steps: JSONValue?) -> JSONValue? {
            guard let a = steps?.array else { return steps }
            return .array(
                a.map { s in
                    guard var o = s.object else { return s }
                    o[key] = nil
                    return .object(o)
                })
        }
        editSpec(&m) { spec in
            if spec["warmup"] != nil { spec["warmup"] = drop(spec["warmup"]) }
            if spec["cooldown"] != nil { spec["cooldown"] = drop(spec["cooldown"]) }
            if let groups = spec["groups"]?.array {
                spec["groups"] = .array(
                    groups.map { g in
                        guard var o = g.object, o["steps"] != nil else { return g }
                        o["steps"] = drop(o["steps"])
                        return .object(o)
                    })
            }
        }
    }
}

/// Whether a missed session is owed or excused.
public enum SkipKind: String, CaseIterable, Sendable { case owed, excused }

/// What a missed session costs.
public enum MissCost: String, CaseIterable, Sendable { case full, light, none }

/// One closed scheduled session in the coach state's ledger.
public struct LedgerEntry: Equatable, Sendable {
    public var ref: SessionRef
    public var snapshot: SessionSnapshot?
    public var closedAtMs: Int64
    public var skip: SkipKind?
    public var skipWhy: String?
    public var writtenOffAtMs: Int64?
    public var writeOffWhy: String?
    public var miss: MissCost

    public init(
        ref: SessionRef, snapshot: SessionSnapshot?, closedAtMs: Int64, skip: SkipKind? = nil, skipWhy: String? = nil,
        writtenOffAtMs: Int64? = nil, writeOffWhy: String? = nil, miss: MissCost = .full
    ) {
        self.ref = ref
        self.snapshot = snapshot
        self.closedAtMs = closedAtMs
        self.skip = skip
        self.skipWhy = skipWhy
        self.writtenOffAtMs = writtenOffAtMs
        self.writeOffWhy = writeOffWhy
        self.miss = miss
    }

    public var json: JSONObject {
        var o = JSONObject(["ref": .string(ref.description)])
        if let snapshot { o["snapshot"] = .object(snapshot.json) }
        o["closedAt"] = .int(closedAtMs)
        if let skip { o["skip"] = .string(skip.rawValue) }
        if let skipWhy { o["skipWhy"] = .string(skipWhy) }
        if let writtenOffAtMs { o["writtenOffAt"] = .int(writtenOffAtMs) }
        if let writeOffWhy { o["writeOffWhy"] = .string(writeOffWhy) }
        if miss != .full { o["miss"] = .string(miss.rawValue) }
        return o
    }

    public static func read(_ v: JSONValue?) -> LedgerEntry? {
        let m = CoachRead.map(v)
        guard let ref = SessionRef.parse(m["ref"]), let closedAt = CoachRead.instant(m["closedAt"]) else { return nil }
        let off = CoachRead.instant(m["writtenOffAt"])
        return LedgerEntry(
            ref: ref, snapshot: SessionSnapshot.read(m["snapshot"]), closedAtMs: closedAt, skip: Read.named(m["skip"]),
            skipWhy: CoachRead.text(m["skipWhy"], 200), writtenOffAtMs: off,
            writeOffWhy: off == nil ? nil : CoachRead.text(m["writeOffWhy"], 200), miss: Read.named(m["miss"]) ?? .full)
    }
}
