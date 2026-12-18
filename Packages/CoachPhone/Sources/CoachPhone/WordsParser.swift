import Actions
import Engine
import Foundation
import Store

// The phone tier's deterministic reader for log by words (`docs/rebuild/plan/coach-brain.md` 3.1 to 3.3,
// `logging-and-inputs.md` 6). No vector pins a sentence's reading (the frozen app had no parser), so its tests are the
// plan's rules, each difference from the frozen app named in `fixtures/known-answers/README.md` with its own test.

/// One thing said: the action input it becomes and the words it came from, kept so every amount and time can be
/// checked against the sentence (rule 4).
public struct LogLine: Sendable, Equatable {
    public var input: EntryLog.Input
    public var day: DayKey
    public var amountWords: String
    /// Nil when no time was said: today means now; an earlier day takes noon and the confirm card.
    public var timeWords: String?
}

public enum ConfirmReason: String, Sendable, Comparable {
    case manyEntries, earlierDay, unusualAmount
    public static func < (a: ConfirmReason, b: ConfirmReason) -> Bool { a.rawValue < b.rawValue }
}

public struct Chip: Sendable, Equatable {
    public var label: String
    public var habitId: String?
    public var quantity: Double?
}

/// What the phone read of a sentence it could not take whole, for the review card and the router.
public struct ParseHint: Sendable, Equatable {
    public enum Reason: String, Sendable { case unreadWords, unknownHabit, tooFarBack, future, badAmount }
    public var reason: Reason
    public var read: [LogLine] = []
    public var unread: [String] = []
    /// "Add a habit: gum?"
    public var addHabit: String?
}

public enum PhoneOutcome: Sendable, Equatable {
    /// Every word read. Applied at once unless `confirm` is non-empty.
    case handled([LogLine], confirm: Set<ConfirmReason>)
    case clarify(question: String, chips: [Chip])
    case notRoutine(hint: ParseHint?)
}

public struct WordsParser: Sendable {
    public var habits: [WordsHabit]
    public var model: DayModel
    public var reachDays: Int
    public var farAboveUsual: @Sendable (_ habitID: String, _ amount: Double) -> Bool

    public init(
        habits: [WordsHabit], model: DayModel, reachDays: Int = EntryLimits.dart.catchUpReach,
        farAboveUsual: @escaping @Sendable (String, Double) -> Bool = { _, _ in false }
    ) {
        self.habits = habits.filter { !$0.archived && !$0.locked && !DartString.trim($0.name).isEmpty }
        self.model = model
        self.reachDays = reachDays
        self.farAboveUsual = farAboveUsual
    }

    /// The confirm card past this many entries.
    public static let confirmAbove = 3

    public func parse(_ text: String, now: Date) -> PhoneOutcome {
        let tokens = Self.tokens(text)
        guard !tokens.isEmpty else { return .notRoutine(hint: nil) }
        if text.contains("?") || Self.questionWords.contains(tokens[0].word) { return .notRoutine(hint: nil) }
        return Reading(parser: self, tokens: tokens, now: now).run()
    }

    /// Rule 4: each line's amount and time are words of the sentence, and they read back to the same values. Run on
    /// every reading, whoever made it.
    public func anchored(_ lines: [LogLine], in text: String, now: Date) -> Bool {
        let words = Self.tokens(text).map(\.word)
        func said(_ phrase: String) -> Bool {
            let p = Self.tokens(phrase).map(\.word)
            guard !p.isEmpty, p.count <= words.count else { return false }
            return (0...(words.count - p.count)).contains { Array(words[$0..<($0 + p.count)]) == p }
        }
        let today = model.day(containing: now)
        return lines.allSatisfy { line in
            let a = Self.tokens(line.amountWords).map(\.word)
            guard said(line.amountWords), case .number(let q, let n)? = Self.amount(a, 0), n == a.count,
                q == line.input.quantity
            else { return false }
            guard let tw = line.timeWords else { return true }
            let t = Self.tokens(tw).map(\.word)
            guard said(tw), let time = Self.time(t, 0), time.length == t.count else { return false }
            let day = time.dayBack.map { today.adding(days: -$0) } ?? line.day
            guard case .at(let at)? = resolve(time, day: day, today: today, now: now) else { return false }
            return at == line.input.at
        }
    }

    // MARK: words

    struct Token {
        var word: String
        var original: String
        /// A comma, full stop or similar followed it.
        var breakAfter: Bool
    }

    static let questionWords: Set<String> = [
        "why", "should", "how", "what", "when", "where", "which", "who", "is", "are", "can", "could", "would",
    ]
    static let separators: Set<String> = ["and", "then", "plus", "&"]
    static let fillers: Set<String> = [
        "had", "have", "i", "i've", "ive", "i'd", "just", "drank", "smoked", "ate", "about", "around", "roughly",
        "also", "another's",
    ]
    static let numberWords: [String: Double] = [
        "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10,
        "eleven": 11, "twelve": 12, "thirteen": 13, "fourteen": 14, "fifteen": 15, "sixteen": 16, "seventeen": 17,
        "eighteen": 18, "nineteen": 19, "twenty": 20, "thirty": 30, "forty": 40, "fifty": 50,
    ]
    static let weekdayNames: [String: Int] = [
        "sunday": 1, "sun": 1, "monday": 2, "mon": 2, "tuesday": 3, "tue": 3, "tues": 3, "wednesday": 4, "wed": 4,
        "thursday": 5, "thu": 5, "thurs": 5, "friday": 6, "fri": 6, "saturday": 7, "sat": 7,
    ]
    /// Units too generic to name a habit by themselves.
    static let genericUnits: Set<String> = ["item", "items", "time", "times"]

    static func tokens(_ text: String) -> [Token] {
        var out: [Token] = []
        for raw in text.split(whereSeparator: { $0.isWhitespace }) {
            var s = String(raw).replacingOccurrences(of: "\u{2019}", with: "'")
            var brk = false
            while let last = s.last, ",.;!?:".contains(last) {
                s.removeLast()
                brk = true
            }
            if s.isEmpty {
                if !out.isEmpty { out[out.count - 1].breakAfter = true }
                continue
            }
            out.append(Token(word: s.lowercased(), original: s, breakAfter: brk))
        }
        return out
    }

    // MARK: amounts

    enum Amount { case number(Double, length: Int), couple(length: Int) }

    static func number(_ w: String) -> Double? {
        if let n = numberWords[w] { return n }
        let u = Array(w.utf8)
        guard !u.isEmpty, u.allSatisfy({ (0x30...0x39).contains($0) || $0 == 0x2E }), u.filter({ $0 == 0x2E }).count <= 1,
            u.first != 0x2E, u.last != 0x2E
        else { return nil }
        return Double(w)
    }

    static func amount(_ w: [String], _ i: Int) -> Amount? {
        guard i < w.count else { return nil }
        let next = i + 1 < w.count ? w[i + 1] : nil
        if w[i] == "a" || w[i] == "couple", next == "couple" || w[i] == "couple" {
            let n = w[i] == "couple" ? 1 : 2
            return .couple(length: n + (i + n < w.count && w[i + n] == "of" ? 1 : 0))
        }
        if w[i] == "half", next == "a" || next == "an" { return .number(0.5, length: 2) }
        if ["a", "an", "another"].contains(w[i]) { return .number(1, length: 1) }
        if let n = number(w[i]) { return .number(n, length: 1) }
        return nil
    }

    // MARK: times and days

    struct Time {
        enum Kind { case clock(hour: Int, minute: Int, meridiem: Bool?), ago(minutes: Int), fixed(hour: Int), now }
        var kind: Kind
        /// Days back the words themselves say ("last night").
        var dayBack: Int?
        var length: Int
    }

    static func clock(_ w: String) -> (Int, Int, Bool?)? {
        var s = w
        var pm: Bool?
        if s.hasSuffix("pm") { pm = true; s.removeLast(2) } else if s.hasSuffix("am") { pm = false; s.removeLast(2) }
        let parts = s.split(separator: ":", omittingEmptySubsequences: false)
        guard (1...2).contains(parts.count), parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isASCII) && $0.allSatisfy(\.isNumber) }),
            let h = Int(parts[0])
        else { return nil }
        let m = parts.count == 2 ? Int(parts[1])! : 0
        guard m < 60, parts.count == 1 || parts[1].count == 2 else { return nil }
        if pm != nil { guard (1...12).contains(h) else { return nil } } else { guard h <= 23 else { return nil } }
        return (h, m, pm)
    }

    static func time(_ w: [String], _ i: Int) -> Time? {
        func at(_ k: Int) -> String? { i + k < w.count ? w[i + k] : nil }
        switch (at(0), at(1)) {
        case ("now", _): return Time(kind: .now, length: 1)
        case ("just", "now"): return Time(kind: .now, length: 2)
        case ("this", "morning"): return Time(kind: .fixed(hour: 9), length: 2)
        case ("this", "afternoon"): return Time(kind: .fixed(hour: 15), length: 2)
        case ("this", "evening"): return Time(kind: .fixed(hour: 19), length: 2)
        case ("tonight", _): return Time(kind: .fixed(hour: 20), length: 1)
        case ("last", "night"): return Time(kind: .fixed(hour: 21), dayBack: 1, length: 2)
        case ("at", "noon"): return Time(kind: .clock(hour: 12, minute: 0, meridiem: true), length: 2)
        case ("at", "midnight"): return Time(kind: .clock(hour: 0, minute: 0, meridiem: false), length: 2)
        case ("at", let c?):
            guard var (h, m, pm) = clock(c) else { return nil }
            var length = 2
            if pm == nil, let mer = at(2), mer == "pm" || mer == "am" {
                guard (1...12).contains(h) else { return nil }
                pm = mer == "pm"
                length = 3
            }
            // "18", "00:30" and "09:30" are 24-hour; "6" and "6:30" could be either.
            if pm == nil, h > 12 || h == 0 || c.hasPrefix("0") { pm = h >= 12 }
            if let p = pm, h <= 12 { h = p ? (h == 12 ? 12 : h + 12) : (h == 12 ? 0 : h) }
            return Time(kind: .clock(hour: h, minute: m, meridiem: pm), length: length)
        case ("half", "an"):
            guard at(2) == "hour", at(3) == "ago" else { return nil }
            return Time(kind: .ago(minutes: 30), length: 4)
        default:
            guard let a = amount(w, i), case .number(let n, let len) = a, n.rounded() == n, n > 0,
                let unit = at(len), at(len + 1) == "ago"
            else { return nil }
            switch unit {
            case "hour", "hours", "hr", "hrs": return Time(kind: .ago(minutes: Int(n) * 60), length: len + 2)
            case "minute", "minutes", "min", "mins": return Time(kind: .ago(minutes: Int(n)), length: len + 2)
            default: return nil
            }
        }
    }

    /// Days back said by the words at `i`, and how many words they take.
    func day(_ w: [String], _ i: Int, today: DayKey) -> (back: Int, length: Int)? {
        func at(_ k: Int) -> String? { i + k < w.count ? w[i + k] : nil }
        if at(0) == "today" { return (0, 1) }
        if at(0) == "yesterday" { return (1, 1) }
        if at(0) == "the", at(1) == "day", at(2) == "before", at(3) == "yesterday" { return (2, 4) }
        var k = 0
        var strictlyBefore = false
        if at(0) == "on" { k = 1 } else if at(0) == "last" { k = 1; strictlyBefore = true }
        if let name = at(k), let wd = Self.weekdayNames[name] {
            let todayWd = model.timeZoneCalendar.component(.weekday, from: model.start(of: today))
            var back = (todayWd - wd + 7) % 7
            if back == 0 && strictlyBefore { back = 7 }
            return (back, k + 1)
        }
        if let a = Self.amount(w, i), case .number(let n, let len) = a, n.rounded() == n, n > 0,
            at(len) == "days" || at(len) == "day", at(len + 1) == "ago"
        {
            return (Int(n), len + 2)
        }
        return nil
    }

    enum Resolved { case at(Date), ambiguous([Date]), future }

    /// The instant `time` names on `day`. A clock time with no am or pm is the latest reading not after now today, and
    /// two readings on an earlier day.
    func resolve(_ time: Time?, day: DayKey, today: DayKey, now: Date) -> Resolved? {
        let cal = model.timeZoneCalendar
        func on(_ h: Int, _ m: Int) -> Date? { EntryChecks.local(day, h, m, calendar: cal) }
        let minute = cal.date(from: cal.dateComponents([.year, .month, .day, .hour, .minute], from: now))!
        func checked(_ d: Date?) -> Resolved? { d.map { $0 > minute ? .future : .at($0) } }
        guard let time else { return day == today ? .at(now) : checked(on(12, 0)) }
        switch time.kind {
        case .now: return day == today ? .at(now) : nil
        case .ago(let m): return day == today ? checked(now.addingTimeInterval(TimeInterval(-m * 60))) : nil
        case .fixed(let h):
            // "this evening" said before seven is now.
            guard let d = on(h, 0) else { return nil }
            return day == today && d > minute ? .at(now) : .at(d)
        case .clock(let h, let m, let meridiem):
            if meridiem != nil || h > 12 || h == 0 { return checked(on(h, m)) }
            let readings = [h == 12 ? 0 : h, h == 12 ? 12 : h + 12].compactMap { on($0, m) }
            if day == today {
                guard let latest = readings.filter({ $0 <= minute }).max() else { return .future }
                return .at(latest)
            }
            return .ambiguous(readings)
        }
    }

    // MARK: names

    struct Name { var habitIds: [String]; var isUnit: Bool; var length: Int }

    static func plurals(_ w: String) -> [String] {
        var out = [w]
        if w.hasSuffix("y"), let p = w.dropLast().last, !"aeiou".contains(p) { out.append(w.dropLast() + "ies") }
        if w.hasSuffix("s") || w.hasSuffix("x") || w.hasSuffix("ch") || w.hasSuffix("sh") { out.append(w + "es") } else {
            out.append(w + "s")
        }
        // A name already plural ("Cigarettes") is said singly too ("a cigarette").
        if w.hasSuffix("ies") { out.append(w.dropLast(3) + "y") }
        if w.hasSuffix("es") { out.append(String(w.dropLast(2))) }
        if w.hasSuffix("s") && !w.hasSuffix("ss") { out.append(String(w.dropLast())) }
        return out
    }

    /// Every phrase that names a habit, by its name, an alias or its own unit word, with the habits it names.
    var lexicon: [[String]: (names: [String], units: [String])] {
        var lex: [[String]: (names: [String], units: [String])] = [:]
        func add(_ phrase: String, _ id: String, unit: Bool) {
            var words = Self.tokens(phrase).map(\.word)
            guard let last = words.popLast() else { return }
            for form in unit ? [last] : Self.plurals(last) {
                let key = words + [form]
                var e = lex[key] ?? ([], [])
                if unit { if !e.units.contains(id) { e.units.append(id) } } else if !e.names.contains(id) { e.names.append(id) }
                lex[key] = e
            }
        }
        for h in habits {
            for n in [h.name] + h.aliases { add(n, h.id, unit: false) }
            for u in Set([h.plural.lowercased(), h.singular.lowercased()]) where !Self.genericUnits.contains(u) {
                add(u, h.id, unit: true)
            }
        }
        return lex
    }

    func name(_ w: [String], _ i: Int, lexicon: [[String]: (names: [String], units: [String])]) -> Name? {
        for len in stride(from: min(4, w.count - i), through: 1, by: -1) {
            guard let e = lexicon[Array(w[i..<(i + len)])] else { continue }
            return e.names.isEmpty
                ? Name(habitIds: e.units, isUnit: true, length: len) : Name(habitIds: e.names, isUnit: false, length: len)
        }
        return nil
    }

    // MARK: reading

    struct Reading {
        let parser: WordsParser
        let tokens: [Token]
        let now: Date

        enum Item {
            case amount(Double, words: String)
            case couple
            case name(Name, words: String)
            case time(Time, words: String)
            case day(Int)
            case of
            case unread(String)
            case clauseBreak
        }

        func run() -> PhoneOutcome {
            let w = tokens.map(\.word)
            let today = parser.model.day(containing: now)
            let lexicon = parser.lexicon
            var items: [Item] = []
            var i = 0
            func words(_ from: Int, _ n: Int) -> String { tokens[from..<(from + n)].map(\.original).joined(separator: " ") }
            while i < w.count {
                let start = i
                if Self.isSeparator(w[i]) {
                    items.append(.clauseBreak)
                    i += 1
                } else if let d = parser.day(w, i, today: today) {
                    items.append(.day(d.back))
                    i += d.length
                } else if let t = WordsParser.time(w, i) {
                    items.append(.time(t, words: words(i, t.length)))
                    i += t.length
                } else if let n = parser.name(w, i, lexicon: lexicon) {
                    items.append(.name(n, words: words(i, n.length)))
                    i += n.length
                } else if let a = WordsParser.amount(w, i) {
                    switch a {
                    case .number(let n, let len):
                        items.append(.amount(n, words: words(i, len)))
                        i += len
                    case .couple(let len):
                        items.append(.couple)
                        i += len
                    }
                } else if w[i] == "of" {
                    items.append(.of)
                    i += 1
                } else if WordsParser.fillers.contains(w[i]) {
                    i += 1
                } else {
                    items.append(.unread(tokens[i].original))
                    i += 1
                }
                if tokens[i - 1].breakAfter, i > start { items.append(.clauseBreak) }
            }
            return build(items, today: today)
        }

        static func isSeparator(_ w: String) -> Bool { WordsParser.separators.contains(w) }

        struct Draft {
            var amount: Double
            var amountWords: String
            var habitIds: [String]?
            var unknown: [String] = []
            var clause: Int
        }

        func build(_ items: [Item], today: DayKey) -> PhoneOutcome {
            var drafts: [Draft] = []
            var unread: [String] = []
            var clauseTime: [Int: (Time, String)] = [:]
            var clauseDay: [Int: Int] = [:]
            var clause = 0
            var current: Draft?
            var couple = false
            var unitIds: [String]?
            func close() {
                if var d = current {
                    if d.habitIds == nil, let u = unitIds { d.habitIds = u }
                    if d.habitIds == nil && d.unknown.isEmpty { unread.append(d.amountWords) } else { drafts.append(d) }
                }
                current = nil
                unitIds = nil
            }
            for item in items {
                switch item {
                case .clauseBreak:
                    close()
                    clause += 1
                case .amount(let n, let words):
                    close()
                    current = Draft(amount: n, amountWords: words, clause: clause)
                case .couple:
                    close()
                    couple = true
                case .of:
                    if current == nil || unitIds == nil && current?.habitIds != nil { unread.append("of") }
                case .name(let n, let words):
                    if let d = current, !d.unknown.isEmpty {
                        // "a bottle of wine": the words before the name are a container, not a habit to add.
                        unread += d.unknown + [words]
                        current!.unknown = []
                        current!.habitIds = []
                        continue
                    }
                    guard current != nil, current!.habitIds == nil else {
                        if !couple { unread.append(words) }
                        continue
                    }
                    if n.isUnit {
                        if unitIds == nil { unitIds = n.habitIds } else { unread.append(words) }
                    } else {
                        let ids = unitIds.map { u in n.habitIds.filter(u.contains) } ?? n.habitIds
                        current!.habitIds = ids
                        unitIds = nil
                        if ids.isEmpty { unread.append(words) }
                    }
                case .time(let t, let words):
                    if clauseTime[clause] != nil { unread.append(words) } else { clauseTime[clause] = (t, words) }
                    if let back = t.dayBack { clauseDay[clause] = back }
                case .day(let back):
                    clauseDay[clause] = back
                case .unread(let word):
                    if let d = current, d.habitIds == nil, unitIds == nil { current!.unknown.append(word) } else { unread.append(word) }
                }
            }
            close()

            if couple {
                return .clarify(
                    question: "How many is a couple?",
                    chips: [Chip(label: "2", quantity: 2), Chip(label: "3", quantity: 3)])
            }
            // A clause with no entry lends its time and day to the entries that said none.
            let entryClauses = Set(drafts.map(\.clause))
            let sharedTime = clauseTime.filter { !entryClauses.contains($0.key) }.first?.value
            let sharedDay = clauseDay.filter { !entryClauses.contains($0.key) }.first?.value

            var lines: [LogLine] = []
            var hint = ParseHint(reason: .unreadWords, unread: unread)
            for d in drafts {
                if !d.unknown.isEmpty {
                    hint.reason = .unknownHabit
                    hint.addHabit = d.unknown.joined(separator: " ").lowercased()
                    continue
                }
                let ids = d.habitIds ?? []
                if ids.count > 1 {
                    return .clarify(
                        question: "Which one?",
                        chips: ids.compactMap { id in
                            parser.habits.first { $0.id == id }.map {
                                Chip(label: "\($0.name), \($0.plural)", habitId: $0.id, quantity: d.amount)
                            }
                        })
                }
                guard let id = ids.first else { continue }
                let back = clauseDay[d.clause] ?? sharedDay ?? 0
                let time = clauseTime[d.clause] ?? sharedTime
                guard back <= parser.reachDays else { return .notRoutine(hint: ParseHint(reason: .tooFarBack, unread: unread)) }
                let day = today.adding(days: -back)
                switch parser.resolve(time?.0, day: day, today: today, now: now) {
                case .at(let at)?:
                    guard d.amount > 0 else {
                        return .notRoutine(hint: ParseHint(reason: .badAmount, read: lines, unread: unread))
                    }
                    let explicit = time != nil || back > 0
                    lines.append(
                        LogLine(
                            input: EntryLog.Input(habitId: id, quantity: d.amount, at: explicit ? at : nil), day: day,
                            amountWords: d.amountWords, timeWords: time?.1))
                case .ambiguous(let readings)?:
                    let f = DateFormatter()
                    f.timeZone = parser.model.timeZone
                    f.locale = Locale(identifier: "en_US_POSIX")
                    f.dateFormat = "HH:mm"
                    return .clarify(
                        question: "Morning or evening?",
                        chips: readings.map { Chip(label: f.string(from: $0), habitId: id, quantity: d.amount) })
                case .future?:
                    return .notRoutine(hint: ParseHint(reason: .future, read: lines, unread: unread))
                case nil:
                    hint.unread.append(time?.1 ?? "")
                }
            }
            hint.read = lines
            guard hint.unread.isEmpty, hint.addHabit == nil, !lines.isEmpty,
                lines.count == drafts.count, parser.anchored(lines, in: tokens.map(\.original).joined(separator: " "), now: now)
            else {
                if lines.isEmpty && hint.addHabit == nil && hint.unread.isEmpty { return .notRoutine(hint: nil) }
                return .notRoutine(hint: hint)
            }
            var confirm = Set<ConfirmReason>()
            if lines.count > WordsParser.confirmAbove { confirm.insert(.manyEntries) }
            if lines.contains(where: { $0.day < today }) { confirm.insert(.earlierDay) }
            if lines.contains(where: { parser.farAboveUsual($0.input.habitId, $0.input.quantity) }) {
                confirm.insert(.unusualAmount)
            }
            return .handled(lines, confirm: confirm)
        }
    }
}

extension DayModel {
    var timeZoneCalendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = timeZone
        return c
    }
}
