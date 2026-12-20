import Foundation
import Store

/// One thing the person wrote, or a feeling logged with no words, as the Journal lists it and search reads it.
public struct JournalItem: Hashable, Sendable, Identifiable {
    public enum Kind: String, CaseIterable, Sendable {
        case entryNote, dayNote, moodNote, urgeWords, followUp
    }

    /// The record's id, with the kind where one record gives two items (a note and its follow-up answer).
    public let id: String
    public let kind: Kind
    /// The record a tap opens.
    public let recordID: String
    public let day: DayKey
    public let at: Date
    /// Opened text; empty for a mood logged with no note.
    public let text: String
    public let habitID: String?
    /// The mood vocabulary's display names for the log's words and families. Search matches these, never stored ids.
    public let moodWords: [String]

    public init(
        id: String, kind: Kind, recordID: String, day: DayKey, at: Date, text: String, habitID: String? = nil,
        moodWords: [String] = []
    ) {
        self.id = id
        self.kind = kind
        self.recordID = recordID
        self.day = day
        self.at = at
        self.text = text
        self.habitID = habitID
        self.moodWords = moodWords
    }
}

/// One item a search found.
public struct SearchHit: Hashable, Sendable {
    public let item: JournalItem
    /// The matched words' places in `item.text`, in order, for the highlight.
    public let matches: [Range<String.Index>]
    /// A mood word that matched with no text to highlight.
    public let moodWord: String?
    public let score: Int

    public init(item: JournalItem, matches: [Range<String.Index>], moodWord: String? = nil, score: Int) {
        self.item = item
        self.matches = matches
        self.moodWord = moodWord
        self.score = score
    }
}

public struct SearchResults: Hashable, Sendable {
    public struct Day: Hashable, Sendable {
        public let day: DayKey
        public let hits: [SearchHit]

        public init(day: DayKey, hits: [SearchHit]) {
            self.day = day
            self.hits = hits
        }
    }

    /// Habits whose name matched, oldest first; a tap opens the habit's page.
    public let habitIDs: [String]
    /// A date the query named ("18 November"); a tap opens that day.
    public let day: DayKey?
    /// Newest day first, the best match first within a day.
    public let days: [Day]

    public init(habitIDs: [String] = [], day: DayKey? = nil, days: [Day] = []) {
        self.habitIDs = habitIDs
        self.day = day
        self.days = days
    }

    public var isEmpty: Bool { habitIDs.isEmpty && day == nil && days.isEmpty }
}

/// The one search: History's field, Settings' link and the coach's `journal.search` table all call `search`. It
/// runs on the phone over opened text and must rank as the frozen app's `lib/notes/note_search.dart` does
/// (fixture `fixtures/known-answers/32-note-search.json`).
public struct JournalIndex: Sendable {
    public struct Habit: Hashable, Sendable {
        public let id: String
        public let name: String
        public let aliases: [String]

        public init(id: String, name: String, aliases: [String] = []) {
            self.id = id
            self.name = name
            self.aliases = aliases
        }
    }

    public let items: [JournalItem]
    public let habits: [Habit]
    /// Documents this phone cannot open: skipped, and counted in one line.
    public let locked: Int
    private let indexed: [Indexed]

    public init(items: [JournalItem], habits: [Habit], locked: Int) {
        self.items = items
        self.habits = habits
        self.locked = locked
        indexed = items.map(Indexed.init)
    }

    /// The Journal's own list: newest day first, optionally one kind.
    public func listed(_ kind: JournalItem.Kind? = nil) -> [SearchResults.Day] {
        let shown = items.filter { kind == nil || $0.kind == kind }
        let byDay = Dictionary(grouping: shown, by: \.day)
        return byDay.keys.sorted(by: >).map { day in
            SearchResults.Day(
                day: day,
                hits: byDay[day]!.sorted { $0.at > $1.at }.map { SearchHit(item: $0, matches: [], score: 0) })
        }
    }

    public func search(_ query: String, today: DayKey, locale: Locale = Locale(identifier: "en_GB")) -> SearchResults {
        let hits = ranked(query)
        var order: [DayKey] = []
        var byDay: [DayKey: [SearchHit]] = [:]
        for hit in hits {
            if byDay[hit.item.day] == nil { order.append(hit.item.day) }
            byDay[hit.item.day, default: []].append(hit)
        }
        let words = Self.terms(query).map(Self.units)
        let named: [Habit] = words.isEmpty ? [] : habits.filter { habit in
            let tokens = ([habit.name] + habit.aliases).flatMap { Self.tokens(Self.folded($0).units).map(\.word) }
            return words.allSatisfy { w in tokens.contains { Self.wordMatches(w, $0) } }
        }
        return SearchResults(
            habitIDs: named.map(\.id), day: Self.day(named: query, today: today, locale: locale),
            days: order.sorted(by: >).map { SearchResults.Day(day: $0, hits: byDay[$0]!) })
    }

    /// Every item matching `query` in its words or its feelings' names, best first: every word (or the query as
    /// written), then some, more of them first; latest first within each. `note_search.dart`'s order.
    public func ranked(_ query: String) -> [SearchHit] {
        let words = Self.terms(query).map(Self.units)
        guard !words.isEmpty else { return [] }
        let phrase = Self.phrase(query)
        var found: [(hit: SearchHit, rank: Int, place: Int)] = []
        for (place, entry) in indexed.enumerated() {
            var matched = Set<Int>()
            var spans: [(Int, Int)] = []
            for token in entry.tokens {
                if let w = words.firstIndex(where: { Self.wordMatches($0, token.word) }) {
                    matched.insert(w)
                    spans.append((token.start, token.end))
                }
            }
            var moodWord: String?
            for (name, tokens) in entry.moodTokens {
                for token in tokens {
                    if let w = words.firstIndex(where: { Self.wordMatches($0, token) }) {
                        matched.insert(w)
                        if moodWord == nil { moodWord = name }
                    }
                }
            }
            guard !matched.isEmpty else { continue }
            let at = Self.firstIndex(of: phrase, in: entry.folded.units)
            if let at { spans.append((at, at + phrase.count)) }
            let item = entry.item
            let ranges = entry.folded.originalSpans(spans).map { s, e in
                String.Index(utf16Offset: s, in: item.text)..<String.Index(utf16Offset: e, in: item.text)
            }
            found.append(
                (SearchHit(item: item, matches: ranges, moodWord: moodWord, score: matched.count),
                 at != nil || matched.count == words.count ? 0 : 1, place))
        }
        return found.sorted { a, b in
            if a.rank != b.rank { return a.rank < b.rank }
            if a.hit.score != b.hit.score { return a.hit.score > b.hit.score }
            if a.hit.item.at != b.hit.item.at { return a.hit.item.at > b.hit.item.at }
            return a.place < b.place
        }.map(\.hit)
    }

    /// Case and diacritics folded, as the Dart function folds them.
    public static func fold(_ text: String) -> String { String(decoding: folded(text).units, as: UTF16.self) }

    /// The query's words less stop words; a query of nothing but stop words keeps them all.
    public static func terms(_ query: String) -> [String] {
        let all = tokens(folded(query).units).map { String(decoding: $0.word, as: UTF16.self) }
        let kept = all.filter { !stopWords.contains($0) }
        var seen = Set<String>()
        return (kept.isEmpty ? all : kept).filter { seen.insert($0).inserted }
    }

    /// A day the query names ("18 November", "18 nov 2025", "November 18", "yesterday"); the latest such day not
    /// after `today`. The query must be the date and nothing else, stop words aside.
    public static func day(named query: String, today: DayKey, locale: Locale = Locale(identifier: "en_GB")) -> DayKey? {
        let words = tokens(folded(query).units).map { String(decoding: $0.word, as: UTF16.self) }
            .filter { !stopWords.contains($0) }
        switch words {
        case ["today"]: return today
        case ["yesterday"]: return today.adding(days: -1)
        default: break
        }
        guard words.count == 2 || words.count == 3 else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        let months = [calendar.monthSymbols, calendar.standaloneMonthSymbols].map { $0.map(fold) }
        func month(_ word: String) -> Int? {
            guard word.count >= 3, word.allSatisfy(\.isLetter) else { return nil }
            for names in months {
                if let i = names.firstIndex(where: { $0.hasPrefix(word) }) { return i + 1 }
            }
            return nil
        }
        func dayOfMonth(_ word: String) -> Int? {
            var digits = word
            for suffix in ["st", "nd", "rd", "th"] where digits.hasSuffix(suffix) { digits.removeLast(2) }
            guard (1...2).contains(digits.count), let n = Int(digits), (1...31).contains(n) else { return nil }
            return n
        }
        let m: Int, d: Int
        if let a = dayOfMonth(words[0]), let b = month(words[1]) {
            (d, m) = (a, b)
        } else if let a = month(words[0]), let b = dayOfMonth(words[1]) {
            (d, m) = (b, a)
        } else {
            return nil
        }
        if words.count == 3 {
            guard words[2].count == 4, let y = Int(words[2]), let named = DayKey(year: y, month: m, day: d), named <= today
            else { return nil }
            return named
        }
        for year in stride(from: today.year, through: today.year - 8, by: -1) {
            if let named = DayKey(year: year, month: m, day: d), named <= today { return named }
        }
        return nil
    }
}

// MARK: - Folding and words, as note_search.dart

extension JournalIndex {
    // English words too common to search by.
    public static let stopWords: Set<String> = [
        "a", "an", "and", "the", "of", "to", "in", "on", "at", "for", "with", "by", "from", "about", "as", "is", "was",
        "were", "be", "been", "am", "are", "it", "its", "i", "me", "my", "we", "our", "you", "your", "he", "she",
        "they", "them", "this", "that", "these", "those", "when", "what", "where", "who", "how", "why", "then", "than",
        "so", "or", "but", "if", "not", "no", "do", "did", "had", "has", "have", "just", "very",
    ]

    private static let bases: [String: String] = [
        "a": "àáâãäåāăąǎ", "c": "çćĉċč", "d": "ďđ", "e": "èéêëēĕėęě", "g": "ĝğġģ", "h": "ĥħ", "i": "ìíîïĩīĭįıǐ",
        "j": "ĵ", "k": "ķ", "l": "ĺļľŀł", "n": "ñńņňŉ", "o": "òóôõöøōŏőǒ", "r": "ŕŗř", "s": "śŝşšș", "t": "ţťŧț",
        "u": "ùúûüũūŭůűųǔ", "w": "ŵ", "y": "ýÿŷ", "z": "źżž", "ss": "ß", "ae": "æ", "oe": "œ", "th": "þ", "'": "‘’ʼ",
    ]

    private static let foldTable: [Unicode.Scalar: String] = {
        var table: [Unicode.Scalar: String] = [:]
        for (base, from) in bases { for c in from.unicodeScalars { table[c] = base } }
        return table
    }()

    private static func isCombiningMark(_ c: UInt32) -> Bool {
        (0x0300...0x036f).contains(c) || (0x1ab0...0x1aff).contains(c) || (0x1dc0...0x1dff).contains(c)
            || (0x20d0...0x20ff).contains(c) || (0xfe20...0xfe2f).contains(c)
    }

    /// Dart lower-cases one character at a time with the simple mapping; Swift exposes only the full one, which
    /// differs for one unconditional character, U+0130, that Dart lowers to a plain "i".
    private static func lowered(_ c: Unicode.Scalar) -> String {
        c.value == 0x0130 ? "i" : c.properties.lowercaseMapping
    }

    /// The folded text in UTF-16 units, and for each unit the span of the original's UTF-16 units it came from.
    struct Folded: Sendable {
        var units: [UInt16] = []
        var from: [Int] = []
        var to: [Int] = []

        func originalSpans(_ spans: [(Int, Int)]) -> [(Int, Int)] {
            let mapped = spans.map { (from[$0.0], to[$0.1 - 1]) }.sorted { $0.0 < $1.0 }
            var merged: [(Int, Int)] = []
            for (s, e) in mapped {
                if let last = merged.last, s <= last.1 {
                    merged[merged.count - 1] = (last.0, max(last.1, e))
                } else {
                    merged.append((s, e))
                }
            }
            return merged
        }
    }

    static func folded(_ original: String) -> Folded {
        var out = Folded()
        var i = 0
        for scalar in original.unicodeScalars {
            let width = scalar.utf16.count
            if isCombiningMark(scalar.value) {
                if !out.to.isEmpty { out.to[out.to.count - 1] = i + width }
                i += width
                continue
            }
            let lower = lowered(scalar)
            let scalars = Array(lower.unicodeScalars)
            let folded = scalars.count == 1 ? foldTable[scalars[0]] ?? lower : lower
            for unit in folded.utf16 {
                out.units.append(unit)
                out.from.append(i)
                out.to.append(i + width)
            }
            i += width
        }
        return out
    }

    static func units(_ s: String) -> [UInt16] { Array(s.utf16) }

    private static func isWordScalar(_ s: Unicode.Scalar) -> Bool {
        switch s.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter, .decimalNumber,
            .letterNumber, .otherNumber:
            true
        default: false
        }
    }

    /// `[\p{L}\p{N}]+(?:'[\p{L}\p{N}]+)*` over folded units, with UTF-16 offsets.
    static func tokens(_ units: [UInt16]) -> [(word: [UInt16], start: Int, end: Int)] {
        var scalars: [(Unicode.Scalar, Int)] = []
        var offset = 0
        for scalar in String(decoding: units, as: UTF16.self).unicodeScalars {
            scalars.append((scalar, offset))
            offset += scalar.utf16.count
        }
        let end = { (k: Int) in k < scalars.count ? scalars[k].1 : offset }
        var result: [(word: [UInt16], start: Int, end: Int)] = []
        var k = 0
        while k < scalars.count {
            guard isWordScalar(scalars[k].0) else {
                k += 1
                continue
            }
            let start = k
            while k < scalars.count, isWordScalar(scalars[k].0) { k += 1 }
            while k + 1 < scalars.count, scalars[k].0 == "'", isWordScalar(scalars[k + 1].0) {
                k += 1
                while k < scalars.count, isWordScalar(scalars[k].0) { k += 1 }
            }
            let s = scalars[start].1, e = end(k)
            result.append((Array(units[s..<e]), s, e))
        }
        return result
    }

    /// A word of three units or more also finds longer words it begins: "wed" finds "wedding".
    static func wordMatches(_ query: [UInt16], _ word: [UInt16]) -> Bool {
        query.count >= 3 ? word.starts(with: query) : word == query
    }

    private static func isSpace(_ s: Unicode.Scalar) -> Bool { s.properties.isWhitespace || s.value == 0xfeff }

    /// The folded query trimmed, each run of spaces made one.
    static func phrase(_ query: String) -> [UInt16] {
        var out = ""
        var pending = false
        for scalar in fold(query).unicodeScalars {
            if isSpace(scalar) {
                pending = !out.isEmpty
            } else {
                if pending { out.append(" ") }
                pending = false
                out.unicodeScalars.append(scalar)
            }
        }
        return Array(out.utf16)
    }

    static func firstIndex(of needle: [UInt16], in haystack: [UInt16]) -> Int? {
        guard !needle.isEmpty, needle.count <= haystack.count else { return nil }
        for i in 0...(haystack.count - needle.count) where haystack[i] == needle[0] {
            if haystack[i..<(i + needle.count)].elementsEqual(needle) { return i }
        }
        return nil
    }

    /// An item with its text folded and split into words, made once per journal read.
    struct Indexed: Sendable {
        let item: JournalItem
        let folded: Folded
        let tokens: [(word: [UInt16], start: Int, end: Int)]
        let moodTokens: [(String, [[UInt16]])]

        init(_ item: JournalItem) {
            self.item = item
            folded = JournalIndex.folded(item.text)
            tokens = JournalIndex.tokens(folded.units)
            moodTokens = item.moodWords.map { ($0, JournalIndex.tokens(JournalIndex.folded($0).units).map(\.word)) }
        }
    }
}
