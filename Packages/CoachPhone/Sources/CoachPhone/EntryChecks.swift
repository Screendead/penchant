import Engine
import Foundation
import Store

// The deterministic half of words to entries, ported from the Flutter app's `lib/say_it/entry_reader.dart` and the
// coach's `habitRefusal` (`lib/train/coach/actions.dart`), case for case against `fixtures/known-answers/23`.
// Strings compare as Dart's do: by UTF-16 unit, never by Swift's canonical equivalence.

/// A sentence about now (log by words) or an account of days missed (catch up).
public enum EntryMode: String, Sendable { case now, days }

/// The bounds shared with `functions/entry_reader.js`. `dart` is the frozen app's; the phone tier passes its own.
public struct EntryLimits: Sendable, Equatable {
    public var maxHabits = 50
    public var maxName = 60
    public var maxUnit = 40
    public var maxAmount: Double = 1000
    public var maxTags = 4
    public var maxTextNow = 500
    public var maxTextDays = 2000
    public var maxEntriesNow = 10
    public var maxEntriesDays = 40
    public var maxDays = 7
    /// How far back catch up offers days.
    public var catchUpReach = 14
    /// `maxNoteLength`, in UTF-16 units.
    public var maxNote = 500

    public static let dart = EntryLimits()

    public func maxText(_ mode: EntryMode) -> Int { mode == .now ? maxTextNow : maxTextDays }
    public func maxEntries(_ mode: EntryMode) -> Int { mode == .now ? maxEntriesNow : maxEntriesDays }
}

/// What words to entries needs of a habit. Built from `Habit`, or directly where a test needs fields the stored
/// reader would refuse (a unit label over 20 units).
public struct WordsHabit: Sendable, Equatable {
    public var id: String
    public var name: String
    public var unit: HabitUnit
    public var unitLabel: String?
    public var unitSingular: String?
    public var createdAtMs: Int64
    public var archived: Bool
    public var locked: Bool
    /// Other names the person uses for it ("flat white" for Coffee). Only the phone tier's grammar reads them.
    public var aliases: [String]

    public init(
        id: String, name: String, unit: HabitUnit = .item, unitLabel: String? = nil, unitSingular: String? = nil,
        createdAtMs: Int64 = 0, archived: Bool = false, locked: Bool = false, aliases: [String] = []
    ) {
        self.id = id
        self.name = name
        self.unit = unit
        self.unitLabel = unitLabel
        self.unitSingular = unitSingular
        self.createdAtMs = createdAtMs
        self.archived = archived
        self.locked = locked
        self.aliases = aliases
    }

    public init(_ h: Habit, aliases: [String] = []) {
        self.init(
            id: h.id, name: h.name, unit: h.unit, unitLabel: h.unitLabel, unitSingular: h.unitSingular,
            createdAtMs: h.createdAt.seconds * 1000 + h.createdAt.nanoseconds / 1_000_000, archived: h.archived,
            locked: h.locked, aliases: aliases)
    }

    /// The Flutter app's `units.plural`: the custom label, else the unit's name plus "s".
    public var plural: String { unitLabel ?? unit.rawValue + "s" }
    /// `units.singular`: the custom singular, else the custom label, else the unit's name.
    public var singular: String { unitLabel.map { unitSingular ?? $0 } ?? unit.rawValue }
}

public struct NumberedHabit: Sendable, Equatable {
    public var number: Int
    public var habit: WordsHabit
}

/// One entry that passed every check; nothing is written until the person saves it.
public struct DraftEntry: Sendable, Equatable {
    public var habit: WordsHabit
    public var number: Int
    public var amount: Double
    /// Dart keeps an int as an int and turns an integral double into one; a finer amount stays a double.
    public var amountIsInt: Bool
    public var at: Date
    public var note: String?
    public var triggers: [String]
}

public struct CheckedEntries: Sendable, Equatable {
    public var entries: [DraftEntry]
    public var dropped: Int
}

/// Why the coach's `log_habit` cannot name a habit.
public enum HabitRefusal: String, Sendable {
    case noHabits = "no_habits"
    case unknownHabit = "unknown_habit"
    case sameName = "same_name"
}

public enum EntryChecks {
    static let weekdays = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

    /// The habits that may be named, numbered from 1 in creation order (then id): unarchived, opened, with a name.
    public static func habits(_ all: [WordsHabit], limits: EntryLimits = .dart) -> [NumberedHabit] {
        let open = all.filter { !$0.archived && !$0.locked && !DartString.trim($0.name).isEmpty }
            .sorted { a, b in
                a.createdAtMs != b.createdAtMs
                    ? a.createdAtMs < b.createdAtMs : DartString.compare(a.id, b.id) < 0
            }
        return open.prefix(limits.maxHabits).enumerated().map { NumberedHabit(number: $0.offset + 1, habit: $0.element) }
    }

    /// The days a reading may use: yesterday and today in now mode, else the picked days up to today, sorted.
    public static func days(_ mode: EntryMode, now: Date, picked: [Date] = [], model: DayModel) -> [DayKey] {
        let today = model.day(containing: now)
        if mode == .now { return [today.adding(days: -1), today] }
        return Set(picked.map(model.day(containing:)).filter { $0 <= today }).sorted()
    }

    /// Everything the frozen app sends to Claude: mode, words, local time, the allowed dates and each habit's number,
    /// name and unit words, cut to their bounds.
    public static func request(
        _ mode: EntryMode, text: String, now: Date, days: [DayKey], habits: [NumberedHabit], model: DayModel,
        limits: EntryLimits = .dart
    ) -> JSONValue {
        let calendar = Self.calendar(model)
        let c = calendar.dateComponents([.hour, .minute], from: now)
        let clock = DartString.pad(c.hour!) + ":" + DartString.pad(c.minute!)
        return .object(
            JSONObject(entries: [
                ("mode", .string(mode.rawValue)),
                ("text", .string(text)),
                ("now", .string(model.day(containing: now).text + "T" + clock)),
                (
                    "dates",
                    .array(
                        days.map { d in
                            let date = calendar.date(from: DateComponents(year: d.year, month: d.month, day: d.day, hour: 12))!
                            return .object(
                                JSONObject(entries: [
                                    ("date", .string(d.text)),
                                    ("weekday", .string(weekdays[calendar.component(.weekday, from: date) - 1])),
                                ]))
                        })
                ),
                (
                    "habits",
                    .array(
                        habits.map { h in
                            .object(
                                JSONObject(entries: [
                                    ("id", .int(Int64(h.number))),
                                    ("name", .string(DartString.prefix(h.habit.name, limits.maxName))),
                                    ("unit", .string(DartString.prefix(h.habit.plural, limits.maxUnit))),
                                    ("unit_one", .string(DartString.prefix(h.habit.singular, limits.maxUnit))),
                                ]))
                        })
                ),
            ]))
    }

    /// The tree's leaves: the only tags a reading may give.
    public static let leafPaths: Set<String> = {
        var out = Set<String>()
        func walk(_ nodes: [TriggerTree.Node], _ prefix: String?) {
            for n in nodes {
                let path = prefix.map { $0 + String(TriggerTree.separator) + n.id } ?? n.id
                if prefix != nil { out.insert(path) }
                walk(n.children, path)
            }
        }
        walk(TriggerTree.roots, nil)
        return out
    }()

    /// A reply's `{entries, dropped}` checked again. A refused entry is dropped whole and counted beside the server's
    /// count; a bad tag is dropped alone; at most `maxEntries(mode)` are kept. Never throws.
    public static func check(
        _ answer: JSONValue?, mode: EntryMode, text: String, now: Date, days: [DayKey], habits: [NumberedHabit],
        model: DayModel, limits: EntryLimits = .dart
    ) -> CheckedEntries {
        let o = answer?.object
        var dropped = 0
        if let d = o?["dropped"]?.int, d > 0 { dropped = Int(d) }
        guard let listed = o?["entries"]?.array else { return CheckedEntries(entries: [], dropped: dropped) }
        let byNumber = Dictionary(uniqueKeysWithValues: habits.map { ($0.number, $0.habit) })
        let dates = Set(days.map(\.text))
        var out: [DraftEntry] = []
        for e in listed {
            let entry = e.object.flatMap {
                checked($0, text: text, now: now, dates: dates, byNumber: byNumber, model: model, limits: limits)
            }
            if let entry, out.count < limits.maxEntries(mode) { out.append(entry) } else { dropped += 1 }
        }
        return CheckedEntries(entries: out, dropped: dropped)
    }

    // The frozen app's `answersTooLong` is not ported: with a note of at most 500 UTF-16 units (6 bytes each when
    // escaped) and four leaf tags, the sealed JSON stays under its 4094-byte bound, so no reading reaches it.
    static func checked(
        _ e: JSONObject, text: String, now: Date, dates: Set<String>, byNumber: [Int: WordsHabit], model: DayModel,
        limits: EntryLimits
    ) -> DraftEntry? {
        guard let n = e["habit"]?.int, let habit = byNumber[Int(n)] else { return nil }
        let amount: Double
        let amountIsInt: Bool
        switch e["amount"] {
        case .int(let i): (amount, amountIsInt) = (Double(i), true)
        case .double(let d) where d.isFinite: (amount, amountIsInt) = (d, d.rounded() == d)
        default: return nil
        }
        guard amount > 0, amount <= limits.maxAmount else { return nil }
        guard let date = e["date"]?.string, dates.contains(date) else { return nil }
        guard let time = e["time"]?.string, let hm = clock(time), let day = DayKey(parsing: date) else { return nil }
        let calendar = Self.calendar(model)
        guard let at = local(day, hm.hour, hm.minute, calendar: calendar) else { return nil }
        // The model is told minutes; a time in the current minute is now.
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: now)
        guard let lastMinute = calendar.date(from: c), at <= lastMinute else { return nil }
        guard let note = e["note"]?.string else { return nil }
        var kept: String?
        if !note.isEmpty {
            if note.utf16.count > limits.maxNote || note.utf16.contains(where: { $0 == 0x0A || $0 == 0x0D }) {
                return nil
            }
            guard !DartString.trim(note).isEmpty, DartString.contains(text, note) else { return nil }
            kept = note
        }
        guard let tags = e["tags"]?.array else { return nil }
        var triggers: [String] = []
        for tag in tags {
            if triggers.count == limits.maxTags { break }
            guard let t = tag.object, let path = t["path"]?.string, let quote = t["quote"]?.string else { continue }
            guard leafPaths.contains(path), !triggers.contains(where: { DartString.equal($0, path) }) else { continue }
            guard !DartString.trim(quote).isEmpty, DartString.contains(text, quote) else { continue }
            triggers.append(path)
        }
        return DraftEntry(
            habit: habit, number: Int(n), amount: amount, amountIsInt: amountIsInt, at: at, note: kept,
            triggers: triggers)
    }

    /// Why `log_habit` cannot name `habit` among `shared`: names compare by Dart's `toLowerCase`, untrimmed.
    public static func habitRefusal(_ habit: String, shared: [String]?) -> HabitRefusal? {
        guard let shared, !shared.isEmpty else { return .noHabits }
        let named = shared.filter { DartString.equal($0.lowercased(), habit.lowercased()) }.count
        return named == 0 ? .unknownHabit : named > 1 ? .sameName : nil
    }

    /// `^([01]\d|2[0-3]):([0-5]\d)$` with ASCII digits and no trailing newline, as Dart's RegExp reads it.
    static func clock(_ s: String) -> (hour: Int, minute: Int)? {
        let u = Array(s.utf16)
        guard u.count == 5, u[2] == 0x3A else { return nil }
        let digits = [u[0], u[1], u[3], u[4]].map { (0x30...0x39).contains($0) ? Int($0 - 0x30) : -1 }
        guard !digits.contains(-1) else { return nil }
        let hour = digits[0] * 10 + digits[1]
        let minute = digits[2] * 10 + digits[3]
        guard hour <= 23, minute <= 59 else { return nil }
        return (hour, minute)
    }

    /// Dart's `DateTime(y, m, d, h, min)` in the calendar's zone: a time that happens twice is its first; a time a
    /// clock change skips is read with the offset before the change, so 01:30 on the spring night is 02:30.
    static func local(_ day: DayKey, _ hour: Int, _ minute: Int, calendar: Calendar) -> Date? {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        guard let wall = utc.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: hour, minute: minute))
        else { return nil }
        let zone = calendar.timeZone
        let before = zone.secondsFromGMT(for: wall.addingTimeInterval(-86_400))
        let after = zone.secondsFromGMT(for: wall.addingTimeInterval(86_400))
        let real = [before, after].map { wall.addingTimeInterval(TimeInterval(-$0)) }
            .filter { zone.secondsFromGMT(for: $0) == Int(wall.timeIntervalSince($0)) }
        return real.min() ?? wall.addingTimeInterval(TimeInterval(-before))
    }

    static func calendar(_ model: DayModel) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = model.timeZone
        return c
    }
}

/// Dart's `String` operations, which work on UTF-16 units.
enum DartString {
    static func isTrimSpace(_ u: Unicode.Scalar) -> Bool {
        switch u.value {
        case 0x09...0x0D, 0x20, 0x85, 0xA0, 0x1680, 0x2000...0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF:
            true
        default: false
        }
    }

    static func trim(_ s: String) -> String {
        let scalars = Array(s.unicodeScalars)
        guard let first = scalars.firstIndex(where: { !isTrimSpace($0) }) else { return "" }
        let last = scalars.lastIndex(where: { !isTrimSpace($0) })!
        var out = String.UnicodeScalarView()
        out.append(contentsOf: scalars[first...last])
        return String(out)
    }

    static func equal(_ a: String, _ b: String) -> Bool { a.utf16.elementsEqual(b.utf16) }

    static func compare(_ a: String, _ b: String) -> Int {
        for (x, y) in zip(a.utf16, b.utf16) where x != y { return x < y ? -1 : 1 }
        return a.utf16.count - b.utf16.count
    }

    static func contains(_ text: String, _ part: String) -> Bool {
        let t = Array(text.utf16)
        let p = Array(part.utf16)
        guard !p.isEmpty else { return true }
        guard p.count <= t.count else { return false }
        for i in 0...(t.count - p.count) where t[i] == p[0] && Array(t[i..<(i + p.count)]) == p { return true }
        return false
    }

    static func prefix(_ s: String, _ n: Int) -> String { String(decoding: Array(s.utf16.prefix(n)), as: UTF16.self) }

    static func pad(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }
}
