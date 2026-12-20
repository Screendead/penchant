import Foundation
import Testing
import Engine
import Store

// Search must rank as the frozen app's `note_search.dart` does; its owner checks `search`, `fold`, `terms` and
// `day(named:)` here against fixtures/known-answers/32-note-search.json.

@Test func theJournalListsNewestDayFirstAndFiltersByKind() {
    let d1 = DayKey(year: 2026, month: 12, day: 8)!, d2 = DayKey(year: 2026, month: 12, day: 6)!
    let items = [
        JournalItem(id: "a", kind: .dayNote, recordID: "a", day: d2, at: Date(timeIntervalSince1970: 100), text: "Clean day."),
        JournalItem(id: "b", kind: .entryNote, recordID: "b", day: d1, at: Date(timeIntervalSince1970: 300), text: "Long day."),
        JournalItem(id: "c", kind: .moodNote, recordID: "c", day: d1, at: Date(timeIntervalSince1970: 400), text: ""),
    ]
    let index = JournalIndex(items: items, habits: [], locked: 1)
    #expect(index.listed().map(\.day) == [d1, d2])
    #expect(index.listed()[0].hits.map(\.item.id) == ["c", "b"])
    #expect(index.listed(.dayNote).flatMap(\.hits).map(\.item.id) == ["a"])
}
