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
    /// Units per amount said: 60 for "an hour" of a habit counted in minutes.
    public var scale: Double = 1
    /// Nil when no time was said: today means now; an earlier day takes noon and the confirm card.
    public var timeWords: String?
    /// The words that named its habit ("flat whites"); nil when only its unit did ("a pint").
    public var name: String?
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
    /// Habits named with no amount ("had coffee"): nothing is invented, so they wait for the review card.
    public var named: [String] = []
    /// The words not read (`unread` and the unknown habit), as the person said them: each a run of the sentence
    /// ("an hour on tiktok"), in its order.
    public var heard: [String] = []
}

/// A number said for mood ("a 7 for mood", "mood 7/10"). Only ratings out of 10 are read.
public struct MoodRating: Sendable, Equatable {
    public var said: Int
    public var outOf: Int
    public var words: String
}

/// A feeling from the person's mood vocabulary, as `mood.log` takes it.
public struct MoodWord: Sendable, Hashable {
    public var family: String
    public var word: String?
    public init(family: String, word: String? = nil) {
        self.family = family
        self.word = word
    }
}

public struct SaidWeight: Sendable, Equatable {
    public var value: Double
    public var unit: MassUnits
    public var words: String
}

/// A craving said in words; its strength is never said, so it always goes to the review card.
public struct SaidUrge: Sendable, Equatable {
    public var habitId: String?
    public var words: String
}

/// Everything read from a sentence: the entries' outcome, and the moods, weights and urges said beside them. The
/// outcome is `handled` only when those too were read whole.
public struct WordsResult: Sendable, Equatable {
    public var outcome: PhoneOutcome
    public var moods: [MoodWord] = []
    public var ratings: [MoodRating] = []
    public var weights: [SaidWeight] = []
    public var urges: [SaidUrge] = []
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
    /// The person's mood words by what they say ("anxious", "on edge").
    public var moodWords: [String: MoodWord]
    /// A weight said without a unit is in these.
    public var massUnit: MassUnits

    public init(
        habits: [WordsHabit], model: DayModel, reachDays: Int = 14,
        moodWords: [String: MoodWord] = [:], massUnit: MassUnits = .kilograms,
        farAboveUsual: @escaping @Sendable (String, Double) -> Bool = { _, _ in false }
    ) {
        self.moodWords = Dictionary(moodWords.map { (Self.tokens($0.key).map(\.word).joined(separator: " "), $0.value) }) { a, _ in a }
        self.massUnit = massUnit
        self.habits = habits.filter { !$0.archived && !$0.locked && !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        self.model = model
        self.reachDays = reachDays
        self.farAboveUsual = farAboveUsual
    }

    /// The confirm card past this many entries.
    public static let confirmAbove = 3

    public func parse(_ text: String, now: Date) -> PhoneOutcome { read(text, now: now).outcome }

    public func read(_ text: String, now: Date) -> WordsResult {
        let tokens = Self.tokens(text)
        guard !tokens.isEmpty else { return WordsResult(outcome: .notRoutine(hint: nil)) }
        if Self.asks(text) { return WordsResult(outcome: .notRoutine(hint: nil)) }
        return Reading(parser: self, tokens: tokens, now: now).run()
    }

    /// The sentence asks for something, so nothing in it is there to log: by its mark, by how it opens, or by a question
    /// inside it ("so how many", "tell me which day").
    public static func asks(_ text: String) -> Bool {
        let words = tokens(text).map(\.word)
        guard let first = words.first(where: { !["so", "and", "ok", "okay", "hey", "hi", "please", "coach", "also", "then"].contains($0) }) else { return false }
        return text.contains("?") || questionWords.contains(first) || askingWords.contains(first)
            || " \(words.joined(separator: " ")) ".range(of: askedInside, options: .regularExpression) != nil
    }

    static let askingWords: Set<String> = ["list", "show", "tell", "compare", "count", "chart", "graph", "plot", "find", "explain", "summarise", "summarize"]
    static let askedInside =
        #" how (many|much|often|long) | (which|what|what's|when|where) (did|do|does|is|was|were|have|has|are) | which (day|week|month|year|time|habit)s? "#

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
            guard said(line.amountWords) else { return false }
            if let amount = Self.amount(a, 0), amount.length == a.count, amount.value * line.scale == line.input.quantity {
            } else if a.count == 1, singularUnits.contains(a[0]), line.input.quantity == line.scale {
            } else {
                return false
            }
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
        "why", "should", "how", "what", "when", "where", "which", "who", "is", "are", "can", "could", "would", "what's", "whats",
        "how's", "hows", "when's", "whens", "who's", "where's", "average", "does", "do",
    ]
    static let separators: Set<String> = ["and", "then", "plus", "&"]
    static let fillers: Set<String> = [
        "had", "have", "i", "i've", "ive", "i'd", "just", "drank", "smoked", "ate", "about", "around", "roughly",
        "also", "another's", "like", "maybe", "probably", "only", "so", "far", "log", "logged", "add", "put", "down",
        "me", "my", "was", "did", "got", "took", "having", "drinking", "smoking", "drunk", "for", "too", "on", "more",
        "already", "earlier", "felt", "feeling", "feel", "feels", "i'm", "im", "am", "mood", "please", "ok", "okay",
        "oh", "um", "x", "in", "today's", "been",
    ]
    /// Feeling words that also say other things ("put me down for", "ok"): read as a mood only after a cue.
    static let everydayWords: Set<String> = [
        "off", "down", "up", "full", "want", "still", "light", "fine", "kind", "high", "open", "close", "free", "rush",
        "ok", "okay", "easy", "quiet", "slow", "stuck", "sure", "seen", "safe", "soft", "sorry", "cross", "green",
        "heavy", "raw", "rough", "spent", "void", "loss", "lost", "hope", "trust", "fancy", "fun", "crush", "beat",
        "drawn", "blank", "empty", "fried", "moved", "warm", "good", "great", "alone", "tight", "hurt", "want", "lust",
        // A drink's, a meal's or a session's ("cheeky pint", "pint of bitter"), or an answer to something ("alright", "nothing today").
        "nothing", "whatever", "alright", "bitter", "sour", "salty", "cheeky", "blue", "bold", "bright", "boring", "chill", "chilled",
        "cloudy", "fuzzy", "gentle", "intense", "lively", "merry", "mad", "neutral", "positive", "romantic", "silly", "snug", "steady",
        "sunny", "tender", "jolly", "limp", "lesser", "love", "loved", "loving", "liking", "hate", "keen", "interested", "impressed",
        "appreciated", "absorbed", "accepted", "achieved", "alert", "connected", "creative", "crushed", "deadline", "detached", "distant",
        "doom", "driven", "dumped", "engaged", "entertained", "excluded", "exposed", "failure", "floored", "fond", "forgotten", "guarded",
        "hanging", "hollow", "hooked", "hyper", "ignored", "included", "itchy", "overlooked", "pointless", "prickly", "protected",
        "pumped", "pushed", "regret", "rested", "rushed", "secure", "settled", "shock", "stirred", "stretched", "stung", "surprise",
        "tickled", "touched", "unexpected", "valued", "wanting", "warmed", "winning", "wiped", "wonder", "wounded",
    ]
    static let moodCues: Set<String> = ["felt", "feel", "feeling", "feels", "mood", "i'm", "im", "am", "was", "been"]
    static let moodQualifiers: Set<String> = [
        "a", "bit", "little", "very", "really", "so", "quite", "pretty", "kinda", "super", "bit", "too", "fairly",
    ]
    static let mealHours: [String: Int] = ["breakfast": 8, "brunch": 11, "lunch": 13, "dinner": 19, "supper": 20]
    static let kilograms: Set<String> = ["kg", "kgs", "kilo", "kilos", "kilograms", "kilogram"]
    static let pounds: Set<String> = ["lb", "lbs", "pound", "pounds"]
    /// Said of a habit counted in minutes, each is sixty of them.
    static let hourWords: Set<String> = ["hour", "hours", "hr", "hrs"]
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

    static func number(_ w: String) -> Double? {
        if let n = numberWords[w] { return n }
        let u = Array(w.utf8)
        guard !u.isEmpty, u.allSatisfy({ (0x30...0x39).contains($0) || $0 == 0x2E }), u.filter({ $0 == 0x2E }).count <= 1,
            u.first != 0x2E, u.last != 0x2E
        else { return nil }
        return Double(w)
    }

    static let months: Set<String> = [
        "january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december",
        "jan", "feb", "mar", "apr", "jun", "jul", "aug", "sep", "sept", "oct", "nov", "dec",
    ]

    /// The number at `i` is a year, a day of a month or a time, never how much. 2000 steps or ml is still an amount.
    static func dates(_ w: [String], _ i: Int, _ n: Double) -> Bool {
        let before = i > 0 ? w[i - 1] : "", after = i + 1 < w.count ? w[i + 1] : ""
        if months.contains(before) || months.contains(after) { return true }
        if ["am", "pm", "o'clock", "oclock"].contains(after) || ["at", "until", "till", "since"].contains(before) { return true }
        guard (1900..<2100).contains(n), n == n.rounded() else { return false }
        return n.truncatingRemainder(dividingBy: 50) != 0 || ["in", "of", "during", "from", "for", "by"].contains(before)
    }

    static func amount(_ w: [String], _ i: Int) -> (value: Double, length: Int)? {
        guard i < w.count else { return nil }
        let next = i + 1 < w.count ? w[i + 1] : nil
        if w[i] == "a" || w[i] == "couple", next == "couple" || w[i] == "couple" {
            let n = w[i] == "couple" ? 1 : 2
            return (2, n + (i + n < w.count && w[i + n] == "of" ? 1 : 0))
        }
        if w[i] == "a", next == "few" { return (3, 2 + (i + 2 < w.count && w[i + 2] == "of" ? 1 : 0)) }
        if w[i] == "half", next == "a" || next == "an" { return (0.5, 2) }
        if ["a", "an", "another"].contains(w[i]) { return (1, 1) }
        if let n = ["once": 1.0, "twice": 2, "thrice": 3][w[i]] { return (n, 1) }
        var word = w[i]
        if word.count > 1, word.hasPrefix("x") { word.removeFirst() } else if word.count > 1, word.hasSuffix("x") { word.removeLast() }
        if let n = number(word) {
            if dates(w, i, n) { return nil }
            // "3 times", "3 x"
            let times = next == "times" || next == "time" || (next == "x" && word == w[i])
            return (n, times ? 2 : 1)
        }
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
        case ("night", _): return Time(kind: .fixed(hour: 21), length: 1)
        case ("last", "night"): return Time(kind: .fixed(hour: 21), dayBack: 1, length: 2)
        case ("in", "the"):
            switch at(2) {
            case "morning": return Time(kind: .fixed(hour: 9), length: 3)
            case "afternoon": return Time(kind: .fixed(hour: 15), length: 3)
            case "evening": return Time(kind: .fixed(hour: 19), length: 3)
            default: return nil
            }
        case ("after", "work"): return Time(kind: .fixed(hour: 18), length: 2)
        case (let p?, let meal?) where ["with", "at", "after", "before", "for", "over"].contains(p) && mealHours[meal] != nil:
            return Time(kind: .fixed(hour: mealHours[meal]!), length: 2)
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
            guard let (n, len) = amount(w, i), n.rounded() == n, n > 0,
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
        if let (n, len) = Self.amount(w, i), n.rounded() == n, n > 0,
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
        func on(_ h: Int, _ m: Int) -> Date? { LocalTime.at(day, h, m, calendar: cal) }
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
            // An other name that is also the habit's unit word ("pints" for Beer) stays a unit, so "2 pints" is 2.
            let unitWords = Set([h.plural.lowercased(), h.singular.lowercased()])
            let aliases = h.aliases.filter { !unitWords.contains($0.lowercased()) }
            for n in [h.name] + aliases { add(n, h.id, unit: false) }
            // "social" for Social media, while no other habit starts with it.
            let first = Self.tokens(h.name).map(\.word)
            if first.count > 1, !habits.contains(where: { $0.id != h.id && Self.tokens($0.name).first?.word == first[0] }) {
                add(first[0], h.id, unit: false)
            }
            // "vaped", "vaping"
            for n in [h.name] + aliases where !n.contains(" ") {
                let w = n.lowercased()
                let stem = w.hasSuffix("e") ? String(w.dropLast()) : w
                for form in [stem + "ed", stem + "ing"] where form != w { add(form, h.id, unit: false) }
            }
            for u in Set([h.plural.lowercased(), h.singular.lowercased()]) where !Self.genericUnits.contains(u) {
                add(u, h.id, unit: true)
            }
            if h.unit == .minute && h.unitLabel == nil {
                for u in ["min", "mins"] + Self.hourWords { add(u, h.id, unit: true) }
            }
        }
        return lex
    }

    /// Unit words that mean one by themselves ("pint at 7", "glass of wine").
    var singularUnits: Set<String> {
        Set(habits.filter { $0.unitLabel != nil }.map { $0.singular.lowercased() }).subtracting(Self.genericUnits)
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
            case name(Name, words: String)
            case time(Time, words: String)
            case day(Int)
            case of
            case unread(String)
            case clauseBreak
            case mood(MoodWord)
            case rating(MoodRating)
            case weight(SaidWeight)
            case urge(SaidUrge)
        }

        func weight(_ w: [String], _ i: Int, words: (Int, Int) -> String) -> (SaidWeight, Int)? {
            func at(_ k: Int) -> String? { i + k < w.count ? w[i + k] : nil }
            var k = 0
            let lead = ["weighed", "weigh", "weight", "weighing", "weighs"].contains(at(0) ?? "")
            if lead {
                k = 1
                while let x = at(k), ["in", "at", "is", "was", "of"].contains(x) { k += 1 }
            }
            guard let raw = at(k) else { return nil }
            var unit: MassUnits?
            var digits = raw
            for (set, u) in [(WordsParser.kilograms, MassUnits.kilograms), (WordsParser.pounds, .pounds)] {
                if let suffix = set.sorted(by: { $0.count > $1.count }).first(where: { raw.hasSuffix($0) && raw.count > $0.count }) {
                    digits = String(raw.dropLast(suffix.count))
                    unit = u
                }
            }
            guard let value = WordsParser.number(digits), value > 0 else { return nil }
            var length = k + 1
            if unit == nil, let u = at(k + 1) {
                if WordsParser.kilograms.contains(u) { unit = .kilograms } else if WordsParser.pounds.contains(u) { unit = .pounds }
                if unit != nil { length += 1 }
            }
            guard lead || unit != nil else { return nil }
            return (SaidWeight(value: value, unit: unit ?? parser.massUnit, words: words(i, length)), length)
        }

        func mood(_ w: [String], _ i: Int, lexicon: [[String]: (names: [String], units: [String])]) -> (MoodWord, Int)? {
            for len in stride(from: min(3, w.count - i), through: 1, by: -1) {
                guard let m = parser.moodWords[w[i..<(i + len)].joined(separator: " ")] else { continue }
                if len == 1, !cued(w, i),
                    WordsParser.everydayWords.contains(w[i]) || WordsParser.fillers.contains(w[i])
                        || parser.name(w, i, lexicon: lexicon) != nil
                {
                    return nil
                }
                return (m, len)
            }
            return nil
        }

        /// "felt a bit low": a feeling word right after "felt", "mood" and the like.
        func cued(_ w: [String], _ i: Int) -> Bool {
            var k = i - 1
            while k >= 0, WordsParser.moodQualifiers.contains(w[k]) { k -= 1 }
            return k >= 0 && WordsParser.moodCues.contains(w[k])
        }

        /// "a 7 for mood", "7/10 for my mood", "mood is a 7", "mood 7 out of 10". The word "mood" must be said.
        func rating(_ w: [String], _ i: Int, lexicon: [[String]: (names: [String], units: [String])], words: (Int, Int) -> String)
            -> (MoodRating, Int)?
        {
            func at(_ k: Int) -> String? { i + k < w.count ? w[i + k] : nil }
            func whole(_ x: String) -> Int? { WordsParser.number(x).flatMap { $0 == $0.rounded() ? Int($0) : nil } }
            func score(_ start: Int) -> (said: Int, outOf: Int, end: Int)? {
                var k = start
                if let a = at(k), a == "a" || a == "an" { k += 1 }
                guard let raw = at(k) else { return nil }
                let parts = raw.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
                guard parts.count <= 2, let said = whole(parts[0]) else { return nil }
                var outOf = 10
                k += 1
                if parts.count == 2 {
                    guard let o = whole(parts[1]) else { return nil }
                    outOf = o
                } else if at(k) == "out", at(k + 1) == "of", let o = at(k + 2).flatMap(whole) {
                    outOf = o
                    k += 3
                }
                guard outOf == 10, (1...10).contains(said) else { return nil }
                return (said, outOf, k)
            }
            if at(0) == "mood" {
                var k = 1
                while let x = at(k), ["is", "was", "at", "score", "of", "rating", "about", "like", "maybe"].contains(x) { k += 1 }
                guard let s = score(k), parser.name(w, i + s.end, lexicon: lexicon) == nil else { return nil }
                return (MoodRating(said: s.said, outOf: s.outOf, words: words(i, s.end)), s.end)
            }
            guard let s = score(0) else { return nil }
            var k = s.end
            while let x = at(k), ["for", "on", "my", "the", "in"].contains(x) { k += 1 }
            guard at(k) == "mood" else { return nil }
            return (MoodRating(said: s.said, outOf: s.outOf, words: words(i, k + 1)), k + 1)
        }

        func urge(_ w: [String], _ i: Int, lexicon: [[String]: (names: [String], units: [String])], words: (Int, Int) -> String)
            -> (SaidUrge, Int)?
        {
            var k = i
            if k < w.count, ["a", "an"].contains(w[k]) { k += 1 }
            guard k < w.count, ["craving", "cravings", "urge", "urges", "craved"].contains(w[k]) else { return nil }
            k += 1
            if k < w.count, ["for", "to"].contains(w[k]) { k += 1 }
            if k < w.count, ["a", "an"].contains(w[k]) { k += 1 }
            if let n = parser.name(w, k, lexicon: lexicon), n.habitIds.count == 1 {
                k += n.length
                return (SaidUrge(habitId: n.habitIds[0], words: words(i, k - i)), k - i)
            }
            return (SaidUrge(habitId: nil, words: words(i, k - i)), k - i)
        }

        func run() -> WordsResult {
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
                } else if let (r, len) = rating(w, i, lexicon: lexicon, words: words) {
                    items.append(.rating(r))
                    i += len
                } else if w[i] == "a", i + 1 < w.count, ["bit", "little"].contains(w[i + 1]) {
                    i += 2
                } else if let d = parser.day(w, i, today: today) {
                    items.append(.day(d.back))
                    i += d.length
                } else if let t = WordsParser.time(w, i) {
                    items.append(.time(t, words: words(i, t.length)))
                    i += t.length
                } else if let (m, len) = weight(w, i, words: words) {
                    items.append(.weight(m))
                    i += len
                } else if let (u, len) = urge(w, i, lexicon: lexicon, words: words) {
                    // Before the moods, which have "craving" too: a drink wanted is not one had.
                    items.append(.urge(u))
                    i += len
                } else if let (m, len) = mood(w, i, lexicon: lexicon) {
                    items.append(.mood(m))
                    i += len
                } else if let n = parser.name(w, i, lexicon: lexicon) {
                    items.append(.name(n, words: words(i, n.length)))
                    i += n.length
                } else if let a = WordsParser.amount(w, i) {
                    items.append(.amount(a.value, words: words(i, a.length)))
                    i += a.length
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
            var result = WordsResult(outcome: .notRoutine(hint: nil))
            var rest: [Item] = []
            for item in items {
                switch item {
                case .mood(let m): result.moods.append(m)
                case .rating(let r): result.ratings.append(r)
                case .weight(let x): result.weights.append(x)
                case .urge(let u): result.urges.append(u)
                default: rest.append(item)
                }
            }
            result.outcome = build(rest, today: today, besides: result)
            return result
        }

        static func isSeparator(_ w: String) -> Bool { WordsParser.separators.contains(w) }

        /// The sentence's own runs holding these words, joined across fillers but not across a comma.
        func heard(_ parts: [String]) -> [String] {
            let lower = tokens.map { $0.original.lowercased() }
            var marked = Set<Int>()
            for part in parts {
                let p = WordsParser.tokens(part).map(\.original).map { $0.lowercased() }
                guard !p.isEmpty, p.count <= lower.count else { continue }
                if let j = (0...(lower.count - p.count)).first(where: { j in
                    Array(lower[j..<(j + p.count)]) == p && !(j..<(j + p.count)).contains(where: marked.contains)
                }) {
                    marked.formUnion(j..<(j + p.count))
                }
            }
            var runs: [[Int]] = []
            for k in marked.sorted() {
                if let last = runs.last?.last, !tokens[last].breakAfter,
                    (last + 1..<k).allSatisfy({ WordsParser.fillers.contains(tokens[$0].word) && !tokens[$0].breakAfter })
                {
                    runs[runs.count - 1] += Array(last + 1...k)
                } else {
                    runs.append([k])
                }
            }
            return runs.map { $0.map { tokens[$0].original }.joined(separator: " ") }
        }

        struct Draft {
            var amount: Double
            var amountWords: String
            var habitIds: [String]?
            var name: String?
            var unknown: [String] = []
            var clause: Int
            var scale: Double = 1
        }

        func build(_ items: [Item], today: DayKey, besides: WordsResult) -> PhoneOutcome {
            var drafts: [Draft] = []
            var unread: [String] = []
            var clauseTime: [Int: (Time, String)] = [:]
            var clauseDay: [Int: Int] = [:]
            var clause = 0
            var current: Draft?
            var unitIds: [String]?
            // A name said before its amount ("vaped twice", "coffee x2").
            var pending: [String]?
            var pendingName: String?
            var named: [String] = []
            func flushPending() {
                if let p = pending { named += p.prefix(1) }
                (pending, pendingName) = (nil, nil)
            }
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
                    flushPending()
                    clause += 1
                case .amount(let n, let words):
                    close()
                    current = Draft(amount: n, amountWords: words, habitIds: pending, name: pendingName, clause: clause)
                    (pending, pendingName) = (nil, nil)
                case .of:
                    if current == nil || unitIds == nil && current?.habitIds != nil { unread.append("of") }
                case .name(let n, let words):
                    if let d = current, !d.unknown.isEmpty {
                        // "a bottle of wine": the words before the name are a container, not a habit to add.
                        unread += d.unknown + [words]
                        named += n.habitIds.prefix(1)
                        current!.unknown = []
                        current!.habitIds = []
                        continue
                    }
                    if let ids = current?.habitIds, !ids.isEmpty, unitIds == nil {
                        // "vape 2 puffs": the unit after the amount; otherwise a new name starts the next one.
                        if n.isUnit, n.habitIds.contains(where: ids.contains) {
                            if WordsParser.hourWords.contains(words.lowercased()),
                                parser.habits.contains(where: { ids.contains($0.id) && $0.unit == .minute })
                            {
                                current!.scale = 60
                            }
                            continue
                        }
                        close()
                    }
                    if current == nil, pending == nil, n.isUnit, n.length == 1,
                        parser.singularUnits.contains(words.lowercased())
                    {
                        current = Draft(amount: 1, amountWords: words, clause: clause)
                        unitIds = n.habitIds
                        continue
                    }
                    guard current != nil, current!.habitIds == nil else {
                        if pending == nil, !n.isUnit || n.habitIds.count == 1 {
                            (pending, pendingName) = (n.habitIds, n.isUnit ? nil : words)
                        } else {
                            unread.append(words)
                        }
                        continue
                    }
                    if n.isUnit {
                        if unitIds == nil { unitIds = n.habitIds } else { unread.append(words) }
                        if WordsParser.hourWords.contains(words.lowercased()),
                            parser.habits.contains(where: { n.habitIds.contains($0.id) && $0.unit == .minute })
                        {
                            current!.scale = 60
                        }
                    } else {
                        let ids = unitIds.map { u in n.habitIds.filter(u.contains) } ?? n.habitIds
                        current!.habitIds = ids
                        current!.name = words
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
                case .mood, .rating, .weight, .urge: break
                }
            }
            close()
            flushPending()

            // A clause with no entry lends its time and day to the entries that said none.
            let entryClauses = Set(drafts.map(\.clause))
            let sharedTime = clauseTime.filter { !entryClauses.contains($0.key) }.first?.value
            let sharedDay = clauseDay.filter { !entryClauses.contains($0.key) }.first?.value

            var lines: [LogLine] = []
            var hint = ParseHint(reason: .unreadWords, unread: unread, named: named)
            var addHabitWords: [String] = []
            let besidesRead = !besides.moods.isEmpty || !besides.ratings.isEmpty || !besides.weights.isEmpty
            for d in drafts {
                if !d.unknown.isEmpty {
                    hint.reason = .unknownHabit
                    // One habit to add per card; any other unknown words stay named as unread.
                    if hint.addHabit == nil {
                        hint.addHabit = d.unknown.joined(separator: " ").lowercased()
                        addHabitWords = [d.amountWords] + d.unknown
                    } else {
                        hint.unread += [d.amountWords] + d.unknown
                    }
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
                            input: EntryLog.Input(habitId: id, quantity: d.amount * d.scale, at: explicit ? at : nil),
                            day: day, amountWords: d.amountWords, scale: d.scale, timeWords: time?.1, name: d.name))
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
            hint.heard = heard(hint.unread + addHabitWords)
            guard hint.unread.isEmpty, hint.addHabit == nil, hint.named.isEmpty, besides.urges.isEmpty,
                !lines.isEmpty || besidesRead,
                lines.count == drafts.count, parser.anchored(lines, in: tokens.map(\.original).joined(separator: " "), now: now)
            else {
                if lines.isEmpty && hint.addHabit == nil && hint.unread.isEmpty && hint.named.isEmpty && !besidesRead
                    && besides.urges.isEmpty
                {
                    return .notRoutine(hint: nil)
                }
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
