import Engine
import Kit
import Store
import SwiftUI

/// History › Journal: everything the person wrote, newest first, with the one search at its top.
struct JournalScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look
    @State private var index: JournalIndex?
    @State private var query: String
    @State private var results: SearchResults?
    @State private var kind: JournalItem.Kind?

    init(query: String = "") {
        _query = State(initialValue: query)
    }

    var body: some View {
        Page("History", back: { navigator.back() }) {
            Text("Journal").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            KitField("Search", text: $query).padding(.top, Space.xl)
            if let index {
                content(index)
            }
        }
        .task(
            id: Built(
                entries: journal.entries, notes: journal.dayNotes, moods: journal.records[.moods] ?? [],
                whole: journal.wholeRevision)
        ) {
            let built = await journal.journalIndex()
            index = built
            results = search(built)
        }
        .onChange(of: query) { if let index { results = search(index) } }
    }

    private struct Built: Equatable {
        let entries: [Entry]
        let notes: [DayNote]
        let moods: [SealedRecord]
        let whole: Int
    }

    private func search(_ index: JournalIndex) -> SearchResults? {
        query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? nil : index.search(query, today: journal.today, locale: journal.locale)
    }

    @ViewBuilder private func content(_ index: JournalIndex) -> some View {
        let kinds = JournalItem.Kind.allCases.filter { k in index.items.contains { $0.kind == k } }
        if kinds.count > 1 {
            WordFlow(spacing: Space.xs) {
                WordChip("All", selected: kind == nil) { kind = nil }
                ForEach(kinds, id: \.self) { k in
                    WordChip(Self.kindName(k), selected: kind == k) { kind = kind == k ? nil : k }
                }
            }
            .padding(.top, Space.m)
        }
        let days = (results?.days ?? index.listed()).compactMap { day -> SearchResults.Day? in
            let hits = day.hits.filter { kind == nil || $0.item.kind == kind }
            return hits.isEmpty ? nil : SearchResults.Day(day: day.day, hits: hits)
        }
        if let results {
            found(results)
        }
        if days.isEmpty, results.map({ $0.habitIDs.isEmpty && $0.day == nil }) ?? true {
            Text(results != nil ? "Nothing found" : "Nothing written yet")
                .type(TypeScale.bodyL, .muted)
                .padding(.top, RowGroup<EmptyView>.gap)
        }
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(days, id: \.day) { day in
                Text(dayHeading(day.day))
                    .type(TypeScale.label, .muted)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, Space.xl)
                ForEach(day.hits, id: \.item.id) { hit in
                    row(hit)
                }
            }
        }
        if index.locked > 0 {
            Text(index.locked == 1 ? "1 item is locked on this phone." : "\(index.locked) items are locked on this phone.")
                .type(TypeScale.bodyS, .muted)
                .padding(.top, Space.xl)
        }
    }

    @ViewBuilder private func found(_ results: SearchResults) -> some View {
        if !results.habitIDs.isEmpty || results.day != nil {
            VStack(spacing: 0) {
                ForEach(results.habitIDs, id: \.self) { id in
                    if let habit = journal.habit(id) { LinkRow(habit.name) { navigator.open(.habit(id: id)) } }
                }
                if let day = results.day {
                    LinkRow(dayHeading(day)) { navigator.open(.historyDay(day, habitID: nil)) }
                }
            }
            .padding(.top, Space.l)
        }
    }

    private func row(_ hit: SearchHit) -> some View {
        let item = hit.item
        let feelings = Self.feelingWords(item.moodWords)
        let matchedFeeling = hit.moodWord.map { [$0] } ?? []
        let words =
            item.text.isEmpty
            ? Self.marked(feelings.joined(separator: ", "), words: matchedFeeling)
            : Self.marked(item.text, ranges: hit.matches)
        return Button {
            open(item)
        } label: {
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text(words)
                    .type(TypeScale.bodyL)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Text(Self.marked(meta(item, feelings: feelings), words: item.text.isEmpty ? [] : matchedFeeling))
                    .type(TypeScale.bodyS, .muted)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, minHeight: Sizes.hitTarget, alignment: .leading)
            .padding(.vertical, Space.s)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .bottom) { Rectangle().fill(look.palette.line.color).frame(height: 1) }
    }

    /// The line under a row: what it is and when.
    private func meta(_ item: JournalItem, feelings: [String]) -> String {
        let time = journal.timeWords(item.at)
        let habit = item.habitID.flatMap { journal.habit($0)?.name }
        switch item.kind {
        case .entryNote: return [habit, time].compactMap { $0 }.joined(separator: " · ")
        case .dayNote: return "Day note"
        case .followUp: return ["Answer", habit].compactMap { $0 }.joined(separator: " · ")
        case .moodNote: return item.text.isEmpty ? time : [feelings.joined(separator: ", "), time].joined(separator: " · ")
        case .urgeWords: return ["Urge", habit, time].compactMap { $0 }.joined(separator: " · ")
        }
    }

    private func dayHeading(_ day: DayKey) -> String {
        day.year == journal.today.year ? journal.dayWords(day) : "\(journal.dayWords(day)) \(day.year)"
    }

    private func open(_ item: JournalItem) {
        switch item.kind {
        case .entryNote: navigator.start(.entryEdit(id: item.recordID))
        case .followUp:
            if item.habitID == nil {
                navigator.start(.dayNote(day: item.day))
            } else {
                navigator.start(.entryEdit(id: item.recordID))
            }
        case .dayNote: navigator.start(.dayNote(day: item.day))
        case .moodNote: navigator.start(.moodEdit(id: item.recordID))
        case .urgeWords: break
        }
    }

    static func kindName(_ kind: JournalItem.Kind) -> String {
        switch kind {
        case .entryNote: "Entries"
        case .dayNote: "Days"
        case .moodNote: "Moods"
        case .urgeWords: "Urges"
        case .followUp: "Answers"
        }
    }

    private static let familyNames = Set(MoodVocabulary.shared.families.map(\.label))

    /// A log's own words without the families they belong to; the families where it names no word.
    static func feelingWords(_ names: [String]) -> [String] {
        var seen = Set<String>()
        let words = names.filter { !familyNames.contains($0) }
        return (words.isEmpty ? names : words).filter { seen.insert($0).inserted }
    }

    static func marked(_ text: String, ranges: [Range<String.Index>]) -> AttributedString {
        var out = AttributedString()
        var at = text.startIndex
        for range in ranges where range.lowerBound >= at {
            out += AttributedString(text[at..<range.lowerBound])
            var match = AttributedString(text[range])
            match.inlinePresentationIntent = .stronglyEmphasized
            match.underlineStyle = .single
            out += match
            at = range.upperBound
        }
        out += AttributedString(text[at...])
        return out
    }

    static func marked(_ text: String, words: [String]) -> AttributedString {
        marked(text, ranges: words.compactMap { text.range(of: $0) }.sorted { $0.lowerBound < $1.lowerBound })
    }
}
