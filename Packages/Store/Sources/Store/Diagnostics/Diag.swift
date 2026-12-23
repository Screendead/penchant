import Foundation

/// Where an event comes from, for the viewer's filter.
public enum DiagArea: String, CaseIterable, Sendable {
    case watch, health, scheduler, claude, coach, writes, sync, sealing, insights, account, export, appLock
}

/// Every event the app records. A new one goes here, never as a string at the call site, so the log's codes are a
/// closed set. Wire names the frozen app also records keep its spelling, so `tools/debug-bundle/` reads both.
public enum DiagCode: String, CaseIterable, Sendable {
    case watchStartAsked = "watch.start.asked"
    case watchStarted = "watch.start.ok"
    case watchStartRefused = "watch.start.refused"
    case watchStartTimeout = "watch.start.timeout"
    case watchFailed = "watch.fail"
    case watchState = "watch.state"
    case watchEnd = "watch.end"
    case healthSync = "health.sync"
    case healthSyncFailed = "health.sync.failed"
    case healthUnavailable = "health.unavailable"
    case schedulerResult = "scheduler.result"
    case schedulerError = "scheduler.error"
    case claudeCall = "claude.call"
    case claudeCallFailed = "claude.call.failed"
    case coachTurnFailed = "coach.turn.failed"
    case coachReplyRefused = "coach.reply.refused"
    case coachActionRefused = "coach.action.refused"
    case coachOpen = "coach.open"
    case coachStateWrite = "coach.state.write"
    case writeRejected = "writes.rejected"
    case writeHeldRefused = "writes.heldRefused"
    case readFailed = "sync.read.failed"
    case sealedOpenFailed = "sealing.open.failed"
    case sealedFileUnreadable = "sealing.file.unreadable"
    case insightsStage = "insights.stage"
    case signedOut = "account.signOut"
    case eraseStarted = "account.erase.start"
    case eraseStep = "account.erase.step"
    case eraseStopped = "account.erase.stopped"
    case exportStarted = "export.start"
    case exportFinished = "export.ok"
    case exportFailed = "export.failed"
    case appLockAsked = "appLock.asked"
    case appLockRefused = "appLock.refused"
    case appLockTurnedItselfOff = "appLock.turnedOff"

    public var wire: String { rawValue }

    public var area: DiagArea {
        DiagArea(rawValue: String(rawValue.prefix { $0 != "." })) ?? .writes
    }

    /// Recorded every time something runs, not when it goes wrong: kept in their own smaller ring so they never
    /// push a rare failure out.
    public var timing: Bool {
        switch self {
        case .coachOpen, .coachStateWrite, .insightsStage: true
        default: false
        }
    }
}

/// What an event may carry. No case holds free text, so nothing a person typed can reach the log.
public enum DiagValue: Equatable, Sendable {
    case bool(Bool)
    case int(Int)
    case number(Double)
    case milliseconds(Int)
    /// A document, session or plan id.
    case id(String)
    /// A reason code or an enum's case name.
    case reason(String)

    /// What an id or a reason that fails its pattern is stored as.
    public static let invalid = "?"

    /// Letters, digits, `_` and `-`, 1 to 64.
    public static func id(checking s: String) -> DiagValue {
        .id(fits(s, first: idCharacters, rest: idCharacters, max: 64) ? s : invalid)
    }

    /// Starts with a letter or digit; then letters, digits, `_`, `.`, `:` and `-`; 64 at most. No spaces, so no
    /// sentence fits.
    public static func reason(checking s: String) -> DiagValue {
        .reason(fits(s, first: alphanumerics, rest: alphanumerics + "_.:-", max: 64) ? s : invalid)
    }

    static let alphanumerics = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"
    static let idCharacters = alphanumerics + "_-"

    static func fits(_ s: String, first: String, rest: String, max: Int) -> Bool {
        guard let head = s.first, s.count <= max, first.contains(head) else { return false }
        return s.dropFirst().allSatisfy(rest.contains)
    }

    public var json: JSONValue {
        switch self {
        case .bool(let b): .bool(b)
        case .int(let n), .milliseconds(let n): .int(Int64(n))
        case .number(let d): .double(d)
        case .id(let s), .reason(let s): .string(s)
        }
    }
}

public struct DiagEvent: Equatable, Sendable {
    public let at: Date
    public let code: DiagCode
    /// Keys are a lowercase letter then up to 23 letters or digits; one that is not is dropped.
    public let values: [String: DiagValue]
    /// The launch that recorded it and its place in that launch: the frozen app's reader drops an event without
    /// them, and a merge of the file with memory keeps one copy of each.
    public let run: String
    public let seq: Int

    public init(at: Date, code: DiagCode, values: [String: DiagValue] = [:], run: String = "", seq: Int = 0) {
        self.at = at
        self.code = code
        self.values = values.filter {
            DiagValue.fits($0.key, first: "abcdefghijklmnopqrstuvwxyz", rest: DiagValue.alphanumerics, max: 24)
        }
        self.run = run
        self.seq = seq
    }

    public func stamped(run: String, seq: Int) -> DiagEvent {
        DiagEvent(at: at, code: code, values: values, run: run, seq: seq)
    }

    /// `{t, c, r, s, f}`, as the frozen app's `DiagEvent.toJson`.
    public var json: JSONValue {
        var o = JSONObject([
            "t": .int(Int64((at.timeIntervalSince1970 * 1000).rounded())), "c": .string(code.wire),
            "r": .string(run), "s": .int(Int64(seq)),
        ])
        if !values.isEmpty {
            o["f"] = .object(JSONObject(entries: values.keys.sorted().map { ($0, values[$0]!.json) }))
        }
        return .object(o)
    }

    /// Nil for anything `json` did not write, or a code this build lacks.
    public init?(json: JSONValue) {
        guard let o = json.object, let t = o["t"]?.int, let wire = o["c"]?.string, let code = DiagCode(rawValue: wire),
            let run = o["r"]?.string, let seq = o["s"]?.int
        else { return nil }
        var values: [String: DiagValue] = [:]
        if let f = o["f"] {
            guard let fields = f.object else { return nil }
            for (key, value) in fields {
                switch value {
                case .bool(let b): values[key] = .bool(b)
                case .int(let n): values[key] = .int(Int(n))
                case .double(let d): values[key] = .number(d)
                case .string(let s): values[key] = .reason(checking: s)
                default: continue
                }
            }
        }
        self.init(at: Date(timeIntervalSince1970: Double(t) / 1000), code: code, values: values, run: run, seq: Int(seq))
    }
}

/// The event log in memory: two rings, pruned by age. The diagnostics owner keeps it in a sealed device file once
/// the journal key loads and forgets it at sign-out and deletion (`EraseTable.DeviceItem.diagnosticsLog`).
public struct DiagRings: Equatable, Sendable {
    public static let eventCap = 2000
    public static let timingCap = 300
    public static let keptFor: TimeInterval = 14 * 24 * 3600

    public private(set) var events: [DiagEvent] = []
    public private(set) var timings: [DiagEvent] = []

    public init() {}

    public mutating func record(_ event: DiagEvent) {
        if event.code.timing {
            timings.append(event)
            if timings.count > Self.timingCap { timings.removeFirst(timings.count - Self.timingCap) }
        } else {
            events.append(event)
            if events.count > Self.eventCap { events.removeFirst(events.count - Self.eventCap) }
        }
    }

    public mutating func prune(now: Date) {
        let floor = now.addingTimeInterval(-Self.keptFor)
        events.removeAll { $0.at < floor }
        timings.removeAll { $0.at < floor }
    }

    /// Adds what `other` holds that these rings lack (by launch and sequence), oldest first, then caps both rings.
    public mutating func merge(_ other: [DiagEvent]) {
        var held = Set((events + timings).map { "\($0.run)/\($0.seq)" })
        let added = other.filter { held.insert("\($0.run)/\($0.seq)").inserted }
        guard !added.isEmpty else { return }
        events = (events + added.filter { !$0.code.timing }).sorted { $0.at < $1.at }
        timings = (timings + added.filter(\.code.timing)).sorted { $0.at < $1.at }
        if events.count > Self.eventCap { events.removeFirst(events.count - Self.eventCap) }
        if timings.count > Self.timingCap { timings.removeFirst(timings.count - Self.timingCap) }
    }

    /// "What happened recently": the newest `limit` of both rings, newest first, in `area` when one is chosen.
    public func recent(_ limit: Int = 200, area: DiagArea? = nil) -> [DiagEvent] {
        Array((events + timings).filter { area == nil || $0.code.area == area }.sorted { $0.at > $1.at }.prefix(limit))
    }
}

/// One launch of the app, as the events name it.
public struct DiagRun: Equatable, Sendable {
    public var build: String?
    public var startedAt: Date

    public init(build: String?, startedAt: Date) {
        self.build = build
        self.startedAt = startedAt
    }
}

/// The sealed device file `diag-events` and the bundle's `events` section: the frozen app's `DiagLog.toJson`,
/// `{v, runs: {id: {build, at}}, events, timings}`, so `tools/debug-bundle/` reads either app's log.
public enum DiagLogFile {
    public static let version = 1
    public static let name = DeviceFileName.diagEvents.rawValue

    public static func json(_ rings: DiagRings, runs: [String: DiagRun]) -> JSONValue {
        let named = Set((rings.events + rings.timings).map(\.run))
        let kept = runs.keys.filter(named.contains).sorted()
        var runObject = JSONObject()
        for id in kept {
            let r = runs[id]!
            var o = JSONObject()
            if let build = r.build { o["build"] = .string(build) }
            o["at"] = .int(Int64((r.startedAt.timeIntervalSince1970 * 1000).rounded()))
            runObject[id] = .object(o)
        }
        return .object(
            JSONObject([
                "v": .int(Int64(version)), "runs": .object(runObject), "events": .array(rings.events.map(\.json)),
                "timings": .array(rings.timings.map(\.json)),
            ]))
    }

    /// Nil for another version or anything that is not a log.
    public static func read(_ json: JSONValue) -> (events: [DiagEvent], runs: [String: DiagRun])? {
        guard let o = json.object, o["v"]?.int == Int64(version) else { return nil }
        let raw = (o["events"]?.array ?? []) + (o["timings"]?.array ?? [])
        var runs: [String: DiagRun] = [:]
        for (id, value) in o["runs"]?.object ?? JSONObject() {
            guard let r = value.object, let at = r["at"]?.int else { continue }
            runs[id] = DiagRun(build: r["build"]?.string, startedAt: Date(timeIntervalSince1970: Double(at) / 1000))
        }
        return (raw.compactMap(DiagEvent.init(json:)), runs)
    }
}

/// A stored document as a Full bundle carries it, the frozen app's `diagDocumentOut`: `{id, data}`, the plaintext
/// fields with the envelope replaced by what it opened to, each value tagged so it reads back to its type.
public enum DiagDocument {
    static let tags: Set<String> = ["$ts", "$dt", "$bytes", "$geo", "$ref", "$double", "$map"]

    public static func json(id: String, data: JSONObject) -> JSONValue {
        .object(JSONObject(["id": .string(id), "data": .object(data)]))
    }

    /// `opened` replaces the `sealed` envelope; a locked document keeps its envelope, as the phone holds it.
    public static func data(_ document: StoredDocument, opened: JSONObject?) -> JSONObject {
        var o = JSONObject()
        for (key, value) in document.data where !(key == "sealed" && opened != nil) { o[key] = self.value(value) }
        for (key, value) in opened ?? JSONObject() { o[key] = self.value(value) }
        return o
    }

    public static func value(_ v: StoredValue) -> JSONValue {
        switch v {
        case .null: .null
        case .bool(let b): .bool(b)
        case .int(let i): .int(i)
        case .double(let d): d.isFinite ? .double(d) : nonFinite(d)
        case .string(let s): .string(s)
        case .timestamp(let s, let n): .object(JSONObject(["$ts": .array([.int(s), .int(n)])]))
        case .bytes(let b): .object(JSONObject(["$bytes": .string(b.base64EncodedString())]))
        case .array(let a): .array(a.map(value))
        case .map(let m): wrapped(JSONObject(entries: m.map { ($0.key, value($0.value)) }))
        }
    }

    /// Opened content is JSON already; only its doubles and tag-shaped maps need the same care.
    public static func value(_ v: JSONValue) -> JSONValue {
        switch v {
        case .double(let d): d.isFinite ? v : nonFinite(d)
        case .array(let a): .array(a.map(value))
        case .object(let o): wrapped(JSONObject(entries: o.map { ($0.key, value($0.value)) }))
        default: v
        }
    }

    /// Dart's spelling, which its `double.parse` reads back.
    static func nonFinite(_ d: Double) -> JSONValue {
        .object(JSONObject(["$double": .string(d.isNaN ? "NaN" : d > 0 ? "Infinity" : "-Infinity")]))
    }

    static func wrapped(_ o: JSONObject) -> JSONValue {
        o.count == 1 && tags.contains(o.keys[0]) ? .object(JSONObject(["$map": .object(o)])) : .object(o)
    }

    public static func timestamp(_ t: Timestamp) -> JSONValue {
        .object(JSONObject(["$ts": .array([.int(t.seconds), .int(t.nanoseconds)])]))
    }
}

/// Where code anywhere records an event: `Diag.event(.writeRejected, ["collection": .reason("activities")])`.
/// One sink for the process, set by the app at launch; before that, and in tests, events go nowhere.
public enum Diag {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var sink: (@Sendable (DiagEvent) -> Void)?

    public static func setSink(_ s: (@Sendable (DiagEvent) -> Void)?) { lock.withLock { sink = s } }

    public static func event(_ code: DiagCode, _ values: [String: DiagValue] = [:], at: Date = Date()) {
        let s = lock.withLock { sink }
        s?(DiagEvent(at: at, code: code, values: values))
    }
}

public enum DiagScope: String, Sendable {
    /// Counts, switches, versions and the event log: nothing a person wrote.
    case state
    /// Everything, unencrypted, for the owner's own Mac.
    case full
}

/// A debug bundle's envelope. `schemaVersion` stays 1 and a section keeps the frozen app's id where it means the
/// same, so `tools/debug-bundle/` replays both apps' bundles.
public enum DiagBundle {
    public static let schemaVersion = 1

    /// A section only a Full bundle carries has an id starting `full.`.
    public static func allowed(sectionID: String, in scope: DiagScope) -> Bool {
        scope == .full || !sectionID.hasPrefix("full.")
    }

    public static func envelope(
        version: String, build: String, os: String, osVersion: String, createdAt: Date, utcOffsetMinutes: Int,
        scope: DiagScope, sections: JSONObject
    ) -> JSONValue {
        let stamp = ISO8601DateFormatter()
        stamp.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var kept = JSONObject()
        for (id, body) in sections where allowed(sectionID: id, in: scope) { kept[id] = body }
        return .object(
            JSONObject([
                "schemaVersion": .int(Int64(schemaVersion)),
                "app": .object(JSONObject(["version": .string(version), "build": .string(build)])),
                "platform": .object(JSONObject(["os": .string(os), "version": .string(osVersion)])),
                "createdAt": .string(stamp.string(from: createdAt)),
                "utcOffsetMinutes": .int(Int64(utcOffsetMinutes)),
                "scope": .string(scope.rawValue),
                "sections": .object(kept),
            ]))
    }
}
