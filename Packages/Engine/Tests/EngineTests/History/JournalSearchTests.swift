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

nonisolated(unsafe) private let vectors: [String: Any] = {
    let url = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("fixtures/known-answers/32-note-search.json")
    let data = (try? Data(contentsOf: url)) ?? Data()
    return ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any]) ?? [:]
}()

private func cases(_ part: String) -> [[String: Any]] {
    ((vectors["cases"] as? [[String: Any]]) ?? []).filter { $0["part"] as? String == part }
}

private let searchZone = TimeZone(identifier: "Europe/London")!

private func journal(_ name: String) -> JournalIndex {
    let notes = ((vectors["journals"] as? [String: Any])?[name] as? [[String: Any]]) ?? []
    let parse = DateFormatter()
    parse.locale = Locale(identifier: "en_US_POSIX")
    parse.timeZone = searchZone
    parse.dateFormat = "yyyy-MM-dd'T'HH:mm"
    let items = notes.map { n in
        JournalItem(
            id: n["key"] as! String, kind: .entryNote, recordID: n["key"] as! String,
            day: DayKey(parsing: n["day"] as! String)!, at: parse.date(from: n["at"] as! String)!,
            text: n["text"] as! String, habitID: n["viceID"] as? String)
    }
    return JournalIndex(items: items, habits: [], locked: 0)
}

@Test func foldsAsTheFrozenApp() {
    let all = cases("fold")
    #expect(all.count >= 10)
    for c in all {
        #expect(JournalIndex.fold(c["text"] as! String) == c["folded"] as! String, "\(c["text"]!)")
    }
}

@Test func dropsStopWordsAsTheFrozenApp() {
    let all = cases("terms")
    #expect(all.count >= 10)
    for c in all {
        #expect(JournalIndex.terms(c["query"] as! String) == c["words"] as! [String], "\(c["query"]!)")
    }
    let stop = (vectors["stopWords"] as? [String]) ?? []
    #expect(Set(stop) == JournalIndex.stopWords)
}

@Test func ranksAndHighlightsAsTheFrozenApp() {
    let all = cases("search")
    #expect(all.count >= 25)
    let indexes = ["work": journal("work"), "small": journal("small")]
    for c in all {
        let name = c["name"] as! String
        let hits = indexes[c["journal"] as! String]!.ranked(c["query"] as! String)
        let want = c["results"] as! [[String: Any]]
        #expect(hits.map(\.item.id) == want.map { $0["key"] as! String }, "\(name)")
        for (hit, w) in zip(hits, want) {
            let spans = hit.matches.map { [$0.lowerBound.utf16Offset(in: hit.item.text), $0.upperBound.utf16Offset(in: hit.item.text)] }
            #expect(spans == w["highlights"] as! [[Int]], "\(name) \(hit.item.id)")
            let words = JournalIndex.terms(c["query"] as! String).count
            #expect(Double(hit.score) / Double(words) == (w["share"] as! NSNumber).doubleValue, "\(name) \(hit.item.id)")
        }
    }
}

private let searchToday = DayKey(year: 2026, month: 12, day: 20)!

@Test func findsAFeelingLoggedWithNoNote() {
    let day = DayKey(year: 2026, month: 12, day: 18)!
    let items = [
        JournalItem(
            id: "m1", kind: .moodNote, recordID: "m1", day: day, at: Date(timeIntervalSince1970: 200), text: "",
            moodWords: ["Anxious", "Fear"]),
        JournalItem(
            id: "m2", kind: .moodNote, recordID: "m2", day: day, at: Date(timeIntervalSince1970: 100), text: "Felt anxious at lunch",
            moodWords: ["Content", "Joy"]),
    ]
    let results = JournalIndex(items: items, habits: [], locked: 0).search("anxious", today: searchToday)
    let hits = results.days.flatMap(\.hits)
    #expect(hits.map(\.item.id) == ["m1", "m2"])
    #expect(hits[0].moodWord == "Anxious" && hits[0].matches.isEmpty)
    #expect(hits[1].moodWord == nil && hits[1].matches.count == 1)
}

@Test func groupsNewestDayFirstBestMatchFirstWithinADay() {
    let d1 = DayKey(year: 2026, month: 12, day: 18)!, d2 = DayKey(year: 2026, month: 12, day: 10)!
    let items = [
        JournalItem(id: "a", kind: .dayNote, recordID: "a", day: d2, at: Date(timeIntervalSince1970: 10), text: "work and the manager"),
        JournalItem(id: "b", kind: .entryNote, recordID: "b", day: d1, at: Date(timeIntervalSince1970: 300), text: "work"),
        JournalItem(id: "c", kind: .entryNote, recordID: "c", day: d1, at: Date(timeIntervalSince1970: 200), text: "manager at work"),
    ]
    let results = JournalIndex(items: items, habits: [], locked: 0).search("work manager", today: searchToday)
    #expect(results.days.map(\.day) == [d1, d2])
    #expect(results.days[0].hits.map(\.item.id) == ["c", "b"])
}

@Test func matchesHabitNamesAndAliases() {
    let habits = [
        JournalIndex.Habit(id: "w", name: "Red wine", aliases: ["vino"]), JournalIndex.Habit(id: "c", name: "Coffee"),
    ]
    let index = JournalIndex(items: [], habits: habits, locked: 0)
    #expect(index.search("wine", today: searchToday).habitIDs == ["w"])
    #expect(index.search("Vino", today: searchToday).habitIDs == ["w"])
    #expect(index.search("cof", today: searchToday).habitIDs == ["c"])
    #expect(index.search("co", today: searchToday).habitIDs.isEmpty)
    #expect(index.search("wine coffee", today: searchToday).habitIDs.isEmpty)
}

@Test func namesADay() {
    func day(_ q: String) -> DayKey? { JournalIndex.day(named: q, today: searchToday) }
    #expect(day("18 November") == DayKey(year: 2026, month: 11, day: 18))
    #expect(day("18th nov") == DayKey(year: 2026, month: 11, day: 18))
    #expect(day("November 18") == DayKey(year: 2026, month: 11, day: 18))
    #expect(day("on 25 December") == DayKey(year: 2025, month: 12, day: 25))
    #expect(day("20 Dec") == searchToday)
    #expect(day("18 nov 2025") == DayKey(year: 2025, month: 11, day: 18))
    #expect(day("29 February") == DayKey(year: 2024, month: 2, day: 29))
    #expect(day("yesterday") == DayKey(year: 2026, month: 12, day: 19))
    #expect(day("today") == searchToday)
    #expect(day("1 jan 2027") == nil)
    #expect(day("31 June") == nil)
    #expect(day("work on 18 November") == nil)
    #expect(day("18") == nil)
    #expect(day("ma 18") == nil)
}
