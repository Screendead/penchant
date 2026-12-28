import Foundation

// The device files the cutover reads once (`chapter-names`, `call-it`, `letters`), ported from
// lib/chapters/chapters_provider.dart (SealedChapterNames.load), lib/call_it/calls.dart (readCalls) and
// lib/letter/letter_store.dart (LetterFile.load). Each takes the opened payload, nil when the file is absent, and
// reads anything it cannot use as nothing.

/// Every sealed file a journal keeps on this phone. All sit in `directory(in:uid:)`, which sign-out and erase remove
/// whole, so a file opened by any other name could outlive them.
public enum DeviceFileName: String, CaseIterable, Sendable {
    case needState = "need-state"
    case planUndo = "plan-undo"
    case diagEvents = "diag-events"
    case habitOtherNames = "habit-other-names"
    case coachReadLines = "coach-read-lines"
    case coachWaiting = "coach-waiting"
    case typedDinners = "typed-dinners"
    case mealPlanning = "meal-planning"
    case healthAsked = "health-asked"
    case healthDaily = "health-daily"
    case healthWritten = "health-written"
    case screenDays = "screen-days"
    case trendsSelection = "trends-selection"
    case checkInPrompts = "checkin-prompts"
    case moodAsks = "mood-asks"
    case sessionRun = "session-run"
    case olderNotes = "older-notes"
    case insightsReport = "insights-report"
    case weeks
    case letters
    case lettersLeft = "letters-left"
    case heldLadder = "held-ladder"

    /// Read and written while the phone is locked: a session followed from the wrist, a check-in answered there, an
    /// entry logged there and written to Health. Kept from the first unlock after a restart, as the journal key and the
    /// outbox are; the rest need the phone unlocked.
    public var opensWhileLocked: Bool { self == .sessionRun || self == .checkInPrompts || self == .healthWritten }

    /// One sign-in's folder under the app's files.
    public static func directory(in files: URL, uid: String) -> URL { files.appending(path: "device").appending(path: uid) }
}

/// Dart's `DateTime.tryParse` on the formats the stores wrote: out-of-range fields roll over, as Dart's do. A
/// time with no zone is local to `zone`.
enum DartDateTime {
    struct Parsed {
        var utcMicros: Int64
        /// Whether the text named a zone (`Z` or an offset): Dart then keeps the value in UTC.
        var isUtc: Bool
    }

    nonisolated(unsafe) static let pattern =
        /([+-]?[0-9]{4,6})-?([0-9][0-9])-?([0-9][0-9])(?:[ T]([0-9][0-9])(?::?([0-9][0-9])(?::?([0-9][0-9])(?:[.,]([0-9]+))?)?)?( ?[zZ]| ?([-+])([0-9][0-9])(?::?([0-9][0-9]))?)?)?/

    static func parse(_ s: String, zone: TimeZone) -> Parsed? {
        guard let m = s.wholeMatch(of: pattern) else { return nil }
        func n(_ x: Substring?) -> Int { x.flatMap { Int($0) } ?? 0 }
        var micros = 0
        if let f = m.7 {
            let digits = String(f.prefix(7)).padding(toLength: 7, withPad: "0", startingAt: 0)
            micros = (Int(digits)! + 5) / 10  // Dart rounds the seventh digit
        }
        let isUtc = m.8 != nil
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = isUtc ? TimeZone(identifier: "UTC")! : zone
        let comps = DateComponents(
            year: n(m.1), month: n(m.2), day: n(m.3), hour: n(m.4), minute: n(m.5), second: n(m.6))
        guard let date = cal.date(from: comps) else { return nil }
        var ms = Int64((date.timeIntervalSince1970 * 1000).rounded()) * 1000 + Int64(micros)
        if m.9 != nil {
            let offset = Int64(n(m.10) * 60 + n(m.11)) * 60_000_000
            ms += m.9 == "-" ? offset : -offset
        }
        return Parsed(utcMicros: ms, isUtc: isUtc)
    }

    /// The calendar fields of an instant: in UTC when `isUtc`, else in `zone`.
    static func fields(_ micros: Int64, isUtc: Bool, zone: TimeZone) -> DateComponents {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = isUtc ? TimeZone(identifier: "UTC")! : zone
        let date = Date(timeIntervalSince1970: TimeInterval(micros.floorDiv(1_000_000)))
        return cal.dateComponents([.year, .month, .day, .hour, .minute, .second, .weekday], from: date)
    }

    static func dayKey(_ c: DateComponents) -> String {
        String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    /// `toUtc().toIso8601String()`.
    static func iso(_ micros: Int64, zone: TimeZone) -> String {
        let c = fields(micros, isUtc: true, zone: zone)
        let sub = micros.floorMod(1_000_000)
        let fraction = sub % 1000 == 0 ? String(format: "%03d", sub / 1000) : String(format: "%06d", sub)
        return String(format: "%04d-%02d-%02dT%02d:%02d:%02d.", c.year!, c.month!, c.day!, c.hour!, c.minute!, c.second!)
            + fraction + "Z"
    }
}

extension Int64 {
    func floorDiv(_ d: Int64) -> Int64 { (self - floorMod(d)) / d }
    func floorMod(_ d: Int64) -> Int64 { ((self % d) + d) % d }
}

/// `chapter-names`: chapter names by the day they start.
public enum ChapterNames {
    public static let file = "chapter-names"

    /// Names by `yyyy-MM-dd`, in the file's order; a key that is no date, or a value that is not text, is dropped.
    public static func read(_ payload: Data?, zone: TimeZone = .current) -> [(day: String, name: String)] {
        guard let payload, let o = (try? JSON.decode(payload))?.object else { return [] }
        var out = [(day: String, name: String)]()
        for (key, value) in o {
            guard let text = value.string, let at = DartDateTime.parse(key, zone: zone) else { continue }
            let day = DartDateTime.dayKey(DartDateTime.fields(at.utcMicros, isUtc: at.isUtc, zone: zone))
            if let i = out.firstIndex(where: { $0.day == day }) { out[i].name = text } else { out.append((day, text)) }
        }
        return out
    }
}

/// One item of a week's call: low, middle and high, as stored (an integer stays one).
public struct CallItem: Equatable, Sendable {
    public var id: String
    public var lo, mid, hi: JSONValue

    static func read(_ v: JSONValue) -> CallItem? {
        guard let o = v.object, let id = o["id"]?.string, !id.isEmpty, let lo = o["lo"]?.number, let mid = o["mid"]?.number,
            let hi = o["hi"]?.number, lo.isFinite, mid.isFinite, hi.isFinite, lo >= 0, lo <= mid, mid <= hi
        else { return nil }
        return CallItem(id: id, lo: o["lo"]!, mid: o["mid"]!, hi: o["hi"]!)
    }

    public var json: JSONObject { JSONObject(["id": .string(id), "lo": lo, "mid": mid, "hi": hi]) }
}

public struct WeekCall: Equatable, Sendable {
    /// The Monday the week starts, `yyyy-MM-dd`.
    public var weekStart: String
    /// When it was made, UTC epoch microseconds.
    public var madeAtMicros: Int64
    public var items: [CallItem]

    static func read(_ v: JSONValue, zone: TimeZone) -> WeekCall? {
        guard let o = v.object, let week = weekStart(o["weekStart"], zone: zone),
            let made = o["madeAt"]?.string.flatMap({ DartDateTime.parse($0, zone: zone) }), let items = o["items"]?.array
        else { return nil }
        var seen = Set<String>()
        let kept = items.compactMap(CallItem.read).filter { seen.insert($0.id).inserted }
        return WeekCall(weekStart: week, madeAtMicros: made.utcMicros, items: kept)
    }

    /// `_parseDay`: a Monday given as `yyyy-MM-dd` that does not roll into another month.
    static func weekStart(_ v: JSONValue?, zone: TimeZone) -> String? {
        guard let s = v?.string, let m = s.wholeMatch(of: /([0-9]{4})-([0-9]{2})-([0-9]{2})/) else { return nil }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        guard let date = cal.date(from: DateComponents(year: Int(m.1)!, month: Int(m.2)!, day: Int(m.3)!)) else { return nil }
        let c = cal.dateComponents([.year, .month, .day, .weekday], from: date)
        guard c.weekday == 2, c.month == Int(m.2)! else { return nil }
        return DartDateTime.dayKey(c)
    }
}

/// `call-it`: the week calls, one per week (the last kept), oldest first.
public enum CallItFile {
    public static let file = "call-it"

    public static func read(_ payload: Data?, zone: TimeZone = .current) -> [WeekCall] {
        guard let payload, let o = (try? JSON.decode(payload))?.object, let calls = o["calls"]?.array else { return [] }
        var byWeek = [(week: String, call: WeekCall)]()
        for raw in calls {
            guard let c = WeekCall.read(raw, zone: zone) else { continue }
            if let i = byWeek.firstIndex(where: { $0.week == c.weekStart }) { byWeek[i].call = c } else { byWeek.append((c.weekStart, c)) }
        }
        return byWeek.map(\.call).sorted { $0.weekStart < $1.weekStart }
    }
}

public struct LetterCounts: Equatable, Sendable {
    public var entries, entryNotes, dayNotes, followUps, leftOut: Int64
    static let keys = ["entries", "entryNotes", "dayNotes", "followUps", "leftOut"]

    public init(entries: Int64, entryNotes: Int64, dayNotes: Int64, followUps: Int64, leftOut: Int64) {
        self.entries = entries
        self.entryNotes = entryNotes
        self.dayNotes = dayNotes
        self.followUps = followUps
        self.leftOut = leftOut
    }

    static func read(_ v: JSONValue?) -> LetterCounts? {
        guard let o = v?.object else { return nil }
        let n = keys.map { k -> Int64? in if case .int(let i)? = o[k], i >= 0 { i } else { nil } }
        guard n.allSatisfy({ $0 != nil }) else { return nil }
        return LetterCounts(entries: n[0]!, entryNotes: n[1]!, dayNotes: n[2]!, followUps: n[3]!, leftOut: n[4]!)
    }

    var json: JSONObject {
        JSONObject(entries: zip(Self.keys, [entries, entryNotes, dayNotes, followUps, leftOut]).map { ($0, .int($1)) })
    }
}

public struct SavedLetter: Equatable, Sendable {
    public var id: String
    public var writtenAtMs, fromMs, toMs: Int64
    public var shortened: Bool
    public var counts: LetterCounts
    public var sections: [(heading: String, body: String)]
    public var toTest: [(title: String, why: String)]
    public var withheld: Int64

    public init(
        id: String, writtenAtMs: Int64, fromMs: Int64, toMs: Int64, shortened: Bool, counts: LetterCounts,
        sections: [(heading: String, body: String)], toTest: [(title: String, why: String)], withheld: Int64
    ) {
        self.id = id
        self.writtenAtMs = writtenAtMs
        self.fromMs = fromMs
        self.toMs = toMs
        self.shortened = shortened
        self.counts = counts
        self.sections = sections
        self.toTest = toTest
        self.withheld = withheld
    }

    static func read(_ v: JSONValue) -> SavedLetter? {
        guard let o = v.object, let id = o["id"]?.string, case .int(let written)? = o["writtenAt"], case .int(let from)? = o["from"],
            case .int(let to)? = o["to"], let shortened = o["shortened"]?.bool, let sections = o["sections"]?.array,
            let toTest = o["toTest"]?.array, case .int(let withheld)? = o["withheld"], let counts = LetterCounts.read(o["counts"])
        else { return nil }
        func pair(_ x: JSONValue, _ a: String, _ b: String) -> (String, String)? {
            guard let m = x.object, let p = m[a]?.string, let q = m[b]?.string else { return nil }
            return (p, q)
        }
        return SavedLetter(
            id: id, writtenAtMs: written, fromMs: from, toMs: to, shortened: shortened, counts: counts,
            sections: sections.compactMap { pair($0, "heading", "body") }, toTest: toTest.compactMap { pair($0, "title", "why") },
            withheld: withheld)
    }

    public var json: JSONObject {
        JSONObject([
            "id": .string(id), "writtenAt": .int(writtenAtMs), "from": .int(fromMs), "to": .int(toMs), "shortened": .bool(shortened),
            "counts": .object(counts.json),
            "sections": .array(sections.map { .object(JSONObject(["heading": .string($0.heading), "body": .string($0.body)])) }),
            "toTest": .array(toTest.map { .object(JSONObject(["title": .string($0.title), "why": .string($0.why)])) }),
            "withheld": .int(withheld),
        ])
    }

    public static func == (a: SavedLetter, b: SavedLetter) -> Bool { a.json == b.json }
}

/// `letters`: the saved letters, newest first as stored; any malformed file reads as none.
public enum LettersFile {
    public static let file = DeviceFileName.letters.rawValue
    /// Dart's DateTime range: a time past it throws, and the load reads the whole file as none.
    static let maxMs: Int64 = 8_640_000_000_000_000

    public static func read(_ payload: Data?) -> [SavedLetter] {
        guard let payload, let o = (try? JSON.decode(payload))?.object, o["v"]?.number == 1, let letters = o["letters"]?.array
        else { return [] }
        let read = letters.compactMap(SavedLetter.read)
        let inRange = read.allSatisfy { [$0.writtenAtMs, $0.fromMs, $0.toMs].allSatisfy { (-maxMs...maxMs).contains($0) } }
        return inRange ? read : []
    }

    /// The file's bytes for `letters`, newest first, in the shape `read` and the frozen app's `LetterFile.load` take.
    public static func payload(_ letters: [SavedLetter]) -> Data {
        JSON.encode(JSONObject(["v": .int(1), "letters": .array(letters.map { .object($0.json) })]))
    }
}
