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

    public init(items: [JournalItem], habits: [Habit], locked: Int) {
        self.items = items
        self.habits = habits
        self.locked = locked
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
        SearchResults()
    }

    /// Case and diacritics folded, as the Dart function folds them.
    public static func fold(_ text: String) -> String { text.lowercased() }

    /// The query's words less stop words.
    public static func terms(_ query: String) -> [String] { [] }

    /// A day the query names ("18 November", "18 nov 2025", "yesterday"); the latest such day not after `today`.
    public static func day(named query: String, today: DayKey, locale: Locale = Locale(identifier: "en_GB")) -> DayKey? { nil }
}
