import Foundation
import Store

// A session as the coach authors it and as a log or ledger entry keeps it: variant ids and doses, never how-to
// text. Port of the frozen app's `lib/train/coach/session_spec.dart`. Step bounds are not ported yet: no table
// session carries them, and a snapshot that has them reads without them.

public enum ZoneType: String, CaseIterable, Sendable {
    /// Heart rate as whole percent of the person's maximum, 40 to 100.
    case hr
    /// Borg 6 to 20.
    case rpe
    /// Reps in reserve, 0 to 5.
    case rir

    var bounds: ClosedRange<Int> {
        switch self {
        case .hr: 40...100
        case .rpe: 6...20
        case .rir: 0...5
        }
    }
}

public struct Zone: Equatable, Sendable {
    public let type: ZoneType
    public let low: Int
    public let high: Int

    public init(_ type: ZoneType, _ low: Int, _ high: Int) {
        self.type = type
        self.low = low
        self.high = high
    }

    public func toJSON() -> JSONValue {
        .object(JSONObject(["type": .string(type.rawValue), "low": .int(Int64(low)), "high": .int(Int64(high))]))
    }

    public init?(json: JSONValue?) {
        let m = CoachRead.object(json)
        guard let t = CoachRead.name(ZoneType.allCases, m["type"]),
            let low = CoachRead.int(m["low"], t.bounds.lowerBound, t.bounds.upperBound),
            let high = CoachRead.int(m["high"], t.bounds.lowerBound, t.bounds.upperBound), low <= high
        else { return nil }
        self.init(t, low, high)
    }
}

public let maxStepSeconds = 14400
public let minMoves = 2
public let maxMoves = 8
public let variantIdMax = 40

func isVariantID(_ s: String) -> Bool {
    s.range(of: "^[a-z][a-z0-9]*(?:-[a-z0-9]+)*$", options: .regularExpression) != nil
}

/// "8–12", "10", "AMRAP", "20–40 s": 1 to 50 reps, or a hold of 5 to 180 seconds.
func repsInBounds(_ reps: String) -> Bool {
    if reps == "AMRAP" { return true }
    let pattern = "^([0-9]{1,3})(?:[–-]([0-9]{1,3}))?( s)?$"
    guard let re = try? NSRegularExpression(pattern: pattern) else { return false }
    let ns = reps as NSString
    guard let m = re.firstMatch(in: reps, range: NSRange(location: 0, length: ns.length)) else { return false }
    func group(_ i: Int) -> String? {
        let r = m.range(at: i)
        return r.location == NSNotFound ? nil : ns.substring(with: r)
    }
    let low = Int(group(1)!)!
    let high = group(2).flatMap { Int($0) } ?? low
    let hold = group(3) != nil
    if low > high { return false }
    return hold ? low >= 5 && high <= 180 : low >= 1 && high <= 50
}

public struct MoveSpec: Equatable, Sendable {
    public let id: String
    public let seconds: Int

    public init(id: String, seconds: Int) {
        self.id = id
        self.seconds = seconds
    }

    public func toJSON() -> JSONValue {
        .object(JSONObject(["id": .string(id), "seconds": .int(Int64(seconds))]))
    }

    public init?(json: JSONValue?) {
        let m = CoachRead.object(json)
        guard let id = m["id"]?.string, let seconds = CoachRead.int(m["seconds"], 10, 600) else { return nil }
        self.init(id: id, seconds: seconds)
    }

    /// 2 to 8 moves; nil for anything else.
    static func list(json: JSONValue?) -> [MoveSpec]? {
        guard let a = json?.array, a.count >= minMoves, a.count <= maxMoves else { return nil }
        var out: [MoveSpec] = []
        for raw in a {
            guard let m = MoveSpec(json: raw) else { return nil }
            out.append(m)
        }
        return out
    }
}

/// One step: a strength variant with sets and reps, or a timed variant.
public struct StepSpec: Equatable, Sendable {
    public var variant: String
    public var name: String?
    public var sets: Int?
    public var reps: String?
    public var restSec: Int?
    public var seconds: Int?
    public var zone: Zone?
    public var cue: String?
    public var kg: Double?
    public var moves: [MoveSpec]
    /// Why part of the stored step was not read: `load`, `moves` or `bounds`.
    public var unread: String?

    public init(
        variant: String, name: String? = nil, sets: Int? = nil, reps: String? = nil, restSec: Int? = nil,
        seconds: Int? = nil, zone: Zone? = nil, cue: String? = nil, kg: Double? = nil, moves: [MoveSpec] = [],
        unread: String? = nil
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
        self.unread = unread
    }

    public func toJSON() -> JSONValue {
        var o = JSONObject()
        o["variant"] = .string(variant)
        o.put("name", name.map { .string($0) })
        o.put("sets", sets.map { .int(Int64($0)) })
        o.put("reps", reps.map { .string($0) })
        o.put("restSec", restSec.map { .int(Int64($0)) })
        o.put("seconds", seconds.map { .int(Int64($0)) })
        o.put("zone", zone?.toJSON())
        o.put("cue", cue.map { .string($0) })
        if let kg { o["kg"] = .double((kg * 100).rounded(.toNearestOrAwayFromZero) / 100) }
        if !moves.isEmpty { o["moves"] = .array(moves.map { $0.toJSON() }) }
        return .object(o)
    }

    public init?(json: JSONValue?) {
        let m = CoachRead.object(json)
        guard let v = m["variant"]?.string, v.utf16.count <= variantIdMax, isVariantID(v) else { return nil }
        let kg = stepKg(m["kg"])
        let moves = MoveSpec.list(json: m["moves"])
        let reps = m["reps"]?.string.flatMap { repsInBounds($0) ? $0 : nil }
        let present: (String) -> Bool = { m[$0].map { !$0.isNull } ?? false }
        self.init(
            variant: v,
            name: CoachRead.text(m["name"], 60),
            sets: CoachRead.int(m["sets"], 1, 6),
            reps: reps,
            restSec: CoachRead.int(m["restSec"], 0, 600),
            seconds: CoachRead.int(m["seconds"], 10, maxStepSeconds),
            zone: Zone(json: m["zone"]),
            cue: CoachRead.text(m["cue"], 120),
            kg: kg,
            moves: moves ?? [],
            unread: present("kg") && kg == nil
                ? "load" : present("moves") && moves == nil ? "moves" : present("bounds") ? "bounds" : nil
        )
        let read: [(String, Bool)] = [
            ("name", name != nil), ("sets", sets != nil), ("reps", self.reps != nil), ("restSec", restSec != nil),
            ("seconds", seconds != nil), ("zone", zone != nil), ("cue", cue != nil),
        ]
        for (k, ok) in read where present(k) && !ok { return nil }
    }
}

/// A step's load in kilograms, 0.5 to 500 with at most two decimals.
func stepKg(_ value: JSONValue?) -> Double? {
    guard let n = value?.number, n.isFinite, n >= 0.5, n <= 500 else { return nil }
    let hundredths = n * 100
    if abs(hundredths - hundredths.rounded()) > 1e-6 { return nil }
    return hundredths.rounded() / 100
}

public struct GroupSpec: Equatable, Sendable {
    public var steps: [StepSpec]
    public var rounds: Int

    public init(steps: [StepSpec], rounds: Int = 1) {
        self.steps = steps
        self.rounds = rounds
    }

    public func toJSON() -> JSONValue {
        .object(JSONObject(["rounds": .int(Int64(rounds)), "steps": .array(steps.map { $0.toJSON() })]))
    }

    public init?(json: JSONValue?) {
        let m = CoachRead.object(json)
        guard let rounds = CoachRead.int(m["rounds"].flatMap { $0.isNull ? nil : $0 } ?? .int(1), 1, 12), let raw = m["steps"]?.array else { return nil }
        var steps: [StepSpec] = []
        for s in raw {
            guard let step = StepSpec(json: s) else { return nil }
            steps.append(step)
        }
        guard !steps.isEmpty, steps.count <= 8 else { return nil }
        self.init(steps: steps, rounds: rounds)
    }
}

public let authoredKinds: [SessionKind] = [.walk, .easy, .intervals, .strength]
public let minHrStopPct = 60
public let maxHrStopPct = 115

public struct SessionSpec: Equatable, Sendable {
    public var kind: SessionKind
    public var title: String
    public var warmup: [StepSpec]
    public var groups: [GroupSpec]
    public var cooldown: [StepSpec]
    public var why: String?
    public var hrStop: Int?
    public var unread: String?

    public init(
        kind: SessionKind, title: String, groups: [GroupSpec], warmup: [StepSpec] = [], cooldown: [StepSpec] = [],
        why: String? = nil, hrStop: Int? = nil, unread: String? = nil
    ) {
        self.kind = kind
        self.title = title
        self.groups = groups
        self.warmup = warmup
        self.cooldown = cooldown
        self.why = why
        self.hrStop = hrStop
        self.unread = unread
    }

    public var steps: [StepSpec] { warmup + groups.flatMap(\.steps) + cooldown }

    public func toJSON() -> JSONValue {
        var o = JSONObject()
        o["kind"] = .string(kind.rawValue)
        o["title"] = .string(title)
        if !warmup.isEmpty { o["warmup"] = .array(warmup.map { $0.toJSON() }) }
        o["groups"] = .array(groups.map { $0.toJSON() })
        if !cooldown.isEmpty { o["cooldown"] = .array(cooldown.map { $0.toJSON() }) }
        o.put("why", why.map { .string($0) })
        o.put("hrStop", hrStop.map { .int(Int64($0)) })
        return .object(o)
    }

    public init?(json: JSONValue?) {
        let m = CoachRead.object(json)
        guard let kind = CoachRead.name(authoredKinds, m["kind"]), let title = CoachRead.text(m["title"], 40) else {
            return nil
        }
        func steps(_ raw: JSONValue?, _ max: Int) -> [StepSpec]? {
            guard let raw, !raw.isNull else { return [] }
            guard let a = raw.array, a.count <= max else { return nil }
            var out: [StepSpec] = []
            for s in a {
                guard let step = StepSpec(json: s) else { return nil }
                out.append(step)
            }
            return out
        }
        guard let warmup = steps(m["warmup"], 4), let cooldown = steps(m["cooldown"], 4),
            let rawGroups = m["groups"]?.array, !rawGroups.isEmpty, rawGroups.count <= 8
        else { return nil }
        var groups: [GroupSpec] = []
        for g in rawGroups {
            guard let group = GroupSpec(json: g) else { return nil }
            groups.append(group)
        }
        let why: String? = m["why"].flatMap { $0.isNull ? nil : CoachRead.text($0, 300) }
        let hrStop = CoachRead.int(m["hrStop"], minHrStopPct, maxHrStopPct)
        let hrStopPresent = m["hrStop"].map { !$0.isNull } ?? false
        self.init(
            kind: kind, title: title, groups: groups, warmup: warmup, cooldown: cooldown, why: why, hrStop: hrStop,
            unread: hrStopPresent && hrStop == nil ? "bounds" : nil)
    }
}

/// A scheduled session's handle: its day and an ordinal the device gave it when it was placed, never reused that
/// day. "2026-12-10/1".
public struct SessionRef: Hashable, Sendable, CustomStringConvertible {
    public let day: DayKey
    public let ordinal: Int

    public init(day: DayKey, ordinal: Int) {
        self.day = day
        self.ordinal = ordinal
    }

    public init?(parsing value: String?) {
        guard let value,
            value.range(of: "^[0-9]{4}-[0-9]{2}-[0-9]{2}/[0-9]{1,2}$", options: .regularExpression) != nil
        else { return nil }
        let parts = value.split(separator: "/")
        guard let day = DayKey(parsing: String(parts[0])), let n = Int(parts[1]) else { return nil }
        self.init(day: day, ordinal: n)
    }

    public var description: String { "\(day.text)/\(ordinal)" }
}

/// A session as it was served, kept with its log and its ledger entry so neither is rebuilt from the current
/// plan or table.
public struct SessionSnapshot: Equatable, Sendable {
    /// The served plan's key: the table's (`n-w03-int`, with `~easy` or `~rest` when readiness eased it) or the
    /// coach's (`c-20261210-1`).
    public var key: String
    public var spec: SessionSpec
    public var minutes: Int

    public init(key: String, spec: SessionSpec, minutes: Int) {
        self.key = key
        self.spec = spec
        self.minutes = minutes
    }

    public func toJSON() -> JSONValue {
        .object(JSONObject(["key": .string(key), "minutes": .int(Int64(minutes)), "spec": spec.toJSON()]))
    }

    public init?(json: JSONValue?) {
        let m = CoachRead.object(json)
        guard let key = CoachRead.text(m["key"], 60), let minutes = CoachRead.int(m["minutes"], 0, 600),
            let spec = SessionSpec(json: m["spec"])
        else { return nil }
        self.init(key: key, spec: spec, minutes: minutes)
    }
}
