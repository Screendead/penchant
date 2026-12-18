import Foundation

// A session as the coach authors it and as a log or ledger entry keeps it, ported from
// lib/train/coach/session_spec.dart, and the ranges a step is held to (`Range`, `StepBounds` in
// lib/train/bounds.dart). Every reader returns nil for what Dart's returns null for, and every writer keeps
// Dart's key order and omitted keys.

/// Dart's `_out` (lib/train/bounds.dart): two decimal places, half away from zero, written as an int when whole.
func dartOut(_ v: Double) -> Double { (v * 100).rounded() / 100 }

func dartNum(_ v: Double) -> JSONValue {
    let r = dartOut(v)
    return r == r.rounded() && abs(r) < 9e15 ? .int(Int64(r)) : .double(r)
}

/// Dart's `value != null` on a map read: JSON null counts as absent.
func given(_ v: JSONValue?) -> Bool { v.map { !$0.isNull } ?? false }

public enum SessionKind: String, CaseIterable, Sendable {
    case walk, easy, intervals, strength, snack

    /// The kinds the coach authors; snacks stay the engine's.
    public static let authored: [SessionKind] = [.walk, .easy, .intervals, .strength]
}

public enum ZoneType: String, CaseIterable, Sendable {
    /// Heart rate as whole percent of the person's maximum, 40 to 100.
    case hr
    /// Borg 6 to 20.
    case rpe
    /// Reps in reserve, 0 to 5.
    case rir

    public var bounds: ClosedRange<Int> {
        switch self {
        case .hr: 40...100
        case .rpe: 6...20
        case .rir: 0...5
        }
    }
}

public struct Zone: Equatable, Sendable {
    public var type: ZoneType
    public var low: Int
    public var high: Int

    public init(_ type: ZoneType, _ low: Int, _ high: Int) {
        self.type = type
        self.low = low
        self.high = high
    }

    public var json: JSONObject {
        JSONObject(["type": .string(type.rawValue), "low": .int(Int64(low)), "high": .int(Int64(high))])
    }

    /// nil unless in bounds with low at most high.
    public static func read(_ v: JSONValue?) -> Zone? {
        let m = CoachRead.map(v)
        guard let t: ZoneType = Read.named(m["type"]) else { return nil }
        let b = (Int64(t.bounds.lowerBound), Int64(t.bounds.upperBound))
        guard let low = CoachRead.int(m["low"], b.0, b.1), let high = CoachRead.int(m["high"], b.0, b.1), low <= high
        else { return nil }
        return Zone(t, Int(low), Int(high))
    }
}

/// "8–12", "10", "AMRAP", "20–40 s": 1 to 50 reps, or a hold of 5 to 180 seconds. ASCII digits only, and no
/// trailing newline, as Dart's `repsPattern`.
public func repsInBounds(_ reps: String) -> Bool {
    if reps == "AMRAP" { return true }
    guard let m = reps.wholeMatch(of: /([0-9]{1,3})(?:[–-]([0-9]{1,3}))?( s)?/) else { return false }
    let low = Int(m.1)!
    let high = m.2.map { Int($0)! } ?? low
    let hold = m.3 != nil
    return low >= (hold ? 5 : 1) && high <= (hold ? 180 : 50) && low <= high
}

/// lib/train/coach/menu.dart's `variantIdMax` and `variantIdPattern`.
public let variantIdMax = 40

func isVariantID(_ s: String) -> Bool {
    DartText.length(s) <= variantIdMax && s.wholeMatch(of: /[a-z][a-z0-9]*(?:-[a-z0-9]+)*/) != nil
}

/// A timed step's longest length in seconds.
public let maxStepSeconds = 14400
public let maxMobilitySeconds = 7200
public let minMoves = 2
public let maxMoves = 8

/// `stepKgIn` (lib/train/loads.dart): 0.5 to 500 with at most two decimals.
func stepKgIn(_ v: JSONValue?) -> Double? {
    guard let n = v?.number, n.isFinite, n >= 0.5, n <= 500 else { return nil }
    let hundredths = n * 100
    guard abs(hundredths - hundredths.rounded()) <= 1e-6 else { return nil }
    return hundredths.rounded() / 100
}

/// One move of a timed step that is a sequence: a menu id and its length, 10 to 600 seconds.
public struct MoveSpec: Equatable, Sendable {
    public var id: String
    public var seconds: Int

    public init(id: String, seconds: Int) {
        self.id = id
        self.seconds = seconds
    }

    public var json: JSONObject { JSONObject(["id": .string(id), "seconds": .int(Int64(seconds))]) }

    public static func read(_ v: JSONValue?) -> MoveSpec? {
        let m = CoachRead.map(v)
        guard let id = m["id"]?.string, let seconds = CoachRead.int(m["seconds"], 10, 600) else { return nil }
        return MoveSpec(id: id, seconds: Int(seconds))
    }

    /// 2 to 8 moves; nil for anything else.
    public static func readList(_ v: JSONValue?) -> [MoveSpec]? {
        guard let a = v?.array, a.count >= minMoves, a.count <= maxMoves else { return nil }
        var out = [MoveSpec]()
        for raw in a {
            guard let m = read(raw) else { return nil }
            out.append(m)
        }
        return out
    }
}

/// One end-pair of a step's bounds (Dart's `Range`; renamed so it does not shadow `Swift.Range`).
public struct BoundsRange: Equatable, Sendable {
    public var low: Double?
    public var high: Double?

    public init(low: Double? = nil, high: Double? = nil) {
        self.low = low
        self.high = high
    }

    public var json: JSONObject {
        var o = JSONObject()
        if let low { o["low"] = dartNum(low) }
        if let high { o["high"] = dartNum(high) }
        return o
    }

    /// nil unless an end is given, every end given reads, and low is at most high. `whole` takes ints only.
    public static func read(_ v: JSONValue?, min: Double, max: Double, whole: Bool = false) -> BoundsRange? {
        guard let o = v?.object else { return nil }
        func end(_ x: JSONValue?) -> Double? {
            guard let n = x?.number, n.isFinite, n >= min, n <= max else { return nil }
            if whole { return x?.int == nil ? nil : n }
            return dartOut(n)
        }
        let low = end(o["low"])
        let high = end(o["high"])
        if (given(o["low"]) && low == nil) || (given(o["high"]) && high == nil) { return nil }
        if low == nil && high == nil { return nil }
        if let low, let high, low > high { return nil }
        return BoundsRange(low: low, high: high)
    }
}

/// What one step is held to: heart rate in whole percent of the maximum, and on a strength step the load of one
/// implement in kilograms and the reps of a set.
public struct StepBounds: Equatable, Sendable {
    public static let minHrPct: Double = 40
    public static let maxHrPct: Double = 110
    public static let maxKg: Double = 500
    public static let maxReps: Double = 100

    public var hr: BoundsRange?
    public var kg: BoundsRange?
    public var reps: BoundsRange?

    public init(hr: BoundsRange? = nil, kg: BoundsRange? = nil, reps: BoundsRange? = nil) {
        self.hr = hr
        self.kg = kg
        self.reps = reps
    }

    public var json: JSONObject {
        var o = JSONObject()
        if let hr { o["hr"] = .object(hr.json) }
        if let kg { o["kg"] = .object(kg.json) }
        if let reps { o["reps"] = .object(reps.json) }
        return o
    }

    /// nil unless at least one range is given and every one given reads.
    public static func read(_ v: JSONValue?) -> StepBounds? {
        guard let o = v?.object else { return nil }
        let hr = BoundsRange.read(o["hr"], min: minHrPct, max: maxHrPct, whole: true)
        let kg = BoundsRange.read(o["kg"], min: 0, max: maxKg)
        let reps = BoundsRange.read(o["reps"], min: 0, max: maxReps, whole: true)
        if (given(o["hr"]) && hr == nil) || (given(o["kg"]) && kg == nil) || (given(o["reps"]) && reps == nil) {
            return nil
        }
        if hr == nil && kg == nil && reps == nil { return nil }
        return StepBounds(hr: hr, kg: kg, reps: reps)
    }
}

/// One step: a strength variant with sets and reps, or a timed variant.
public struct StepSpec: Equatable, Sendable {
    /// A menu id.
    public var variant: String
    /// The menu's name when the device kept the snapshot.
    public var name: String?
    public var sets: Int?
    public var reps: String?
    public var restSec: Int?
    public var seconds: Int?
    public var zone: Zone?
    public var cue: String?
    /// One implement's load in kilograms.
    public var kg: Double?
    /// A timed step's moves in turn; empty for a step that is one move.
    public var moves: [MoveSpec]
    public var bounds: StepBounds?
    /// `load`, `moves` or `bounds` when that part was given and did not read; never written.
    public var unread: String?

    public init(
        variant: String, name: String? = nil, sets: Int? = nil, reps: String? = nil, restSec: Int? = nil,
        seconds: Int? = nil, zone: Zone? = nil, cue: String? = nil, kg: Double? = nil, moves: [MoveSpec] = [],
        bounds: StepBounds? = nil, unread: String? = nil
    ) {
        self.variant = variant
        self.name = name
        self.sets = sets
        self.reps = reps
        self.restSec = restSec
        self.seconds = seconds
        self.zone = zone
        self.cue = cue
        self.kg = kg
        self.moves = moves
        self.bounds = bounds
        self.unread = unread
    }

    /// This step without its bounds, as a log keeps it.
    public var withoutBounds: StepSpec {
        StepSpec(
            variant: variant, name: name, sets: sets, reps: reps, restSec: restSec, seconds: seconds, zone: zone,
            cue: cue, kg: kg, moves: moves)
    }

    public var json: JSONObject {
        var o = JSONObject(["variant": .string(variant)])
        if let name { o["name"] = .string(name) }
        if let sets { o["sets"] = .int(Int64(sets)) }
        if let reps { o["reps"] = .string(reps) }
        if let restSec { o["restSec"] = .int(Int64(restSec)) }
        if let seconds { o["seconds"] = .int(Int64(seconds)) }
        if let zone { o["zone"] = .object(zone.json) }
        if let cue { o["cue"] = .string(cue) }
        if let kg { o["kg"] = .double((kg * 100).rounded() / 100) }
        if !moves.isEmpty { o["moves"] = .array(moves.map { .object($0.json) }) }
        if let bounds { o["bounds"] = .object(bounds.json) }
        return o
    }

    /// nil when the variant id does not read or a dose given is out of bounds. A load, moves or bounds that do not
    /// read leave the step with `unread` set.
    public static func read(_ v: JSONValue?) -> StepSpec? {
        let m = CoachRead.map(v)
        guard let variant = m["variant"]?.string, isVariantID(variant) else { return nil }
        let kg = stepKgIn(m["kg"])
        let moves = MoveSpec.readList(m["moves"])
        let bounds = StepBounds.read(m["bounds"])
        let unread: String? =
            given(m["kg"]) && kg == nil
            ? "load" : given(m["moves"]) && moves == nil ? "moves" : given(m["bounds"]) && bounds == nil ? "bounds" : nil
        let step = StepSpec(
            variant: variant, name: CoachRead.text(m["name"], 60), sets: CoachRead.int(m["sets"], 1, 6).map(Int.init),
            reps: m["reps"]?.string.flatMap { repsInBounds($0) ? $0 : nil },
            restSec: CoachRead.int(m["restSec"], 0, 600).map(Int.init),
            seconds: CoachRead.int(m["seconds"], 10, Int64(maxStepSeconds)).map(Int.init), zone: Zone.read(m["zone"]),
            cue: CoachRead.text(m["cue"], 120), kg: kg, moves: moves ?? [], bounds: bounds, unread: unread)
        let read: [(String, Bool)] = [
            ("name", step.name != nil), ("sets", step.sets != nil), ("reps", step.reps != nil),
            ("restSec", step.restSec != nil), ("seconds", step.seconds != nil), ("zone", step.zone != nil),
            ("cue", step.cue != nil),
        ]
        for (k, ok) in read where given(m[k]) && !ok { return nil }
        return step
    }
}

public struct GroupSpec: Equatable, Sendable {
    public var steps: [StepSpec]
    /// 1 to 12.
    public var rounds: Int

    public init(steps: [StepSpec], rounds: Int = 1) {
        self.steps = steps
        self.rounds = rounds
    }

    public var json: JSONObject {
        JSONObject(["rounds": .int(Int64(rounds)), "steps": .array(steps.map { .object($0.json) })])
    }

    public static func read(_ v: JSONValue?) -> GroupSpec? {
        let m = CoachRead.map(v)
        let rawRounds = given(m["rounds"]) ? m["rounds"] : .int(1)
        guard let rounds = CoachRead.int(rawRounds, 1, 12), let raw = m["steps"]?.array else { return nil }
        var steps = [StepSpec]()
        for s in raw {
            guard let step = StepSpec.read(s) else { return nil }
            steps.append(step)
        }
        guard !steps.isEmpty, steps.count <= 8 else { return nil }
        return GroupSpec(steps: steps, rounds: Int(rounds))
    }
}

public struct SessionSpec: Equatable, Sendable {
    public static let minHrStopPct: Int64 = 60
    public static let maxHrStopPct: Int64 = 115
    /// Most steps a session lists (warm-up, groups' steps and cool-down).
    public static let maxSteps = 20

    public var kind: SessionKind
    /// 1 to 40 characters.
    public var title: String
    public var warmup: [StepSpec]
    public var groups: [GroupSpec]
    public var cooldown: [StepSpec]
    /// Up to 300 characters.
    public var why: String?
    /// 60 to 115, whole percent of the person's maximum.
    public var hrStop: Int?
    /// `bounds` when an `hrStop` was given that did not read; never written.
    public var unread: String?

    public init(
        kind: SessionKind, title: String, warmup: [StepSpec] = [], groups: [GroupSpec], cooldown: [StepSpec] = [],
        why: String? = nil, hrStop: Int? = nil, unread: String? = nil
    ) {
        self.kind = kind
        self.title = title
        self.warmup = warmup
        self.groups = groups
        self.cooldown = cooldown
        self.why = why
        self.hrStop = hrStop
        self.unread = unread
    }

    /// Every step in order: warm-up, each group's steps once, cool-down.
    public var steps: [StepSpec] { warmup + groups.flatMap(\.steps) + cooldown }

    /// This session without its steps' bounds, as a log keeps it.
    public var withoutBounds: SessionSpec {
        var s = self
        s.warmup = warmup.map(\.withoutBounds)
        s.groups = groups.map { GroupSpec(steps: $0.steps.map(\.withoutBounds), rounds: $0.rounds) }
        s.cooldown = cooldown.map(\.withoutBounds)
        return s
    }

    public var json: JSONObject {
        var o = JSONObject(["kind": .string(kind.rawValue), "title": .string(title)])
        if !warmup.isEmpty { o["warmup"] = .array(warmup.map { .object($0.json) }) }
        o["groups"] = .array(groups.map { .object($0.json) })
        if !cooldown.isEmpty { o["cooldown"] = .array(cooldown.map { .object($0.json) }) }
        if let why { o["why"] = .string(why) }
        if let hrStop { o["hrStop"] = .int(Int64(hrStop)) }
        return o
    }

    /// nil unless kind, title, groups and every step read.
    public static func read(_ v: JSONValue?) -> SessionSpec? {
        let m = CoachRead.map(v)
        guard let kind: SessionKind = Read.named(m["kind"]), SessionKind.authored.contains(kind),
            let title = CoachRead.text(m["title"], 40)
        else { return nil }
        func steps(_ raw: JSONValue?, _ max: Int) -> [StepSpec]? {
            guard given(raw) else { return [] }
            guard let a = raw?.array, a.count <= max else { return nil }
            var out = [StepSpec]()
            for s in a {
                guard let step = StepSpec.read(s) else { return nil }
                out.append(step)
            }
            return out
        }
        guard let warmup = steps(m["warmup"], 4), let cooldown = steps(m["cooldown"], 4),
            let rawGroups = m["groups"]?.array, !rawGroups.isEmpty, rawGroups.count <= 8
        else { return nil }
        var groups = [GroupSpec]()
        for g in rawGroups {
            guard let group = GroupSpec.read(g) else { return nil }
            groups.append(group)
        }
        let hrStop = CoachRead.int(m["hrStop"], minHrStopPct, maxHrStopPct)
        return SessionSpec(
            kind: kind, title: title, warmup: warmup, groups: groups, cooldown: cooldown,
            why: given(m["why"]) ? CoachRead.text(m["why"], 300) : nil, hrStop: hrStop.map(Int.init),
            unread: given(m["hrStop"]) && hrStop == nil ? "bounds" : nil)
    }
}

/// A scheduled session's handle: its day and an ordinal the device gave it when it was placed. "2026-12-10/1".
public struct SessionRef: Hashable, Sendable, CustomStringConvertible {
    /// `yyyy-MM-dd`.
    public var day: String
    public var ordinal: Int

    public init(day: String, ordinal: Int) {
        self.day = day
        self.ordinal = ordinal
    }

    /// Dart's `toString`: the ordinal without leading zeros.
    public var description: String { "\(day)/\(ordinal)" }

    public static func parse(_ v: JSONValue?) -> SessionRef? {
        guard let s = v?.string, let m = s.wholeMatch(
                of: /([0-9]{4}-[0-9]{2}-[0-9]{2})\/([0-9]{1,2})/.matchingSemantics(.unicodeScalar)),
            let day = validDayKey(.string(String(m.1)))
        else { return nil }
        return SessionRef(day: day, ordinal: Int(m.2)!)
    }
}

/// A session as it was served, kept with its log and with its ledger entry so neither is rebuilt from the plan.
public struct SessionSnapshot: Equatable, Sendable {
    /// The served plan's key: the table's (`n-w03-int`, with `~easy` or `~rest`) or the coach's (`c-20261210-1`).
    public var key: String
    public var spec: SessionSpec
    public var minutes: Int

    public init(key: String, spec: SessionSpec, minutes: Int) {
        self.key = key
        self.spec = spec
        self.minutes = minutes
    }

    public var json: JSONObject {
        JSONObject(["key": .string(key), "minutes": .int(Int64(minutes)), "spec": .object(spec.json)])
    }

    /// This snapshot as a log keeps it: without the steps' bounds.
    public var forLog: SessionSnapshot { SessionSnapshot(key: key, spec: spec.withoutBounds, minutes: minutes) }

    public static func read(_ v: JSONValue?) -> SessionSnapshot? {
        let m = CoachRead.map(v)
        guard let key = CoachRead.text(m["key"], 60), let minutes = CoachRead.int(m["minutes"], 0, 600),
            let spec = SessionSpec.read(m["spec"])
        else { return nil }
        return SessionSnapshot(key: key, spec: spec, minutes: Int(minutes))
    }
}
