import Foundation
import Testing
import Engine
import Store

@Test func aLetterCoversMonthsBackOrThisYear() {
    #expect(LetterSpan.usual(insightsToday) == .thisYear && LetterSpan.usual(DayKey(year: 2026, month: 6, day: 2)!) == .threeMonths)
    #expect(LetterSpan.thisYear.range(today: insightsToday) == DayKey(year: 2026, month: 1, day: 1)!...insightsToday)
    #expect(LetterSpan.year.range(today: insightsToday).lowerBound == DayKey(year: 2025, month: 12, day: 21)!)
    let march31 = DayKey(year: 2026, month: 3, day: 31)!
    #expect(LetterSpan.month.range(today: march31).lowerBound == DayKey(year: 2026, month: 3, day: 1)!)
    #expect(LetterSpan.allCases.map(\.name) == ["1 month", "3 months", "6 months", "12 months", "This year"])
}

private func letterEntry(_ n: Int, _ at: Date, note: String?) -> Entry {
    var data: StoredFields = [
        ("viceID", .string("wine")), ("quantity", .int(1)), ("ownerID", .string("u")),
        ("createdAt", .timestamp(seconds: Int64(at.timeIntervalSince1970), nanoseconds: 0)),
        ("triggers", .array([.string("feeling/stressed")])),
    ]
    if let note { data.append(("note", .string(note))) }
    return Entry(id: "e\(n)", document: StoredDocument(id: "e\(n)", data: data), opened: nil)
}

/// What a letter sends: notes and tags only with Notes, figures as digit strings, and a period over the budget
/// trimmed from its start with `shortened` set, never over the budget.
@Test func aLetterSendsOnlyWhatItMayAndFitsItsBudget() throws {
    let habit = Habit(
        id: "wine", document: StoredDocument(id: "wine", data: [("name", .string("Wine")), ("unit", .string("glass"))]), opened: nil)
    let entries = (0..<300).map { n in letterEntry(n, insightsWhen(insightsToday.adding(days: -n), 20), note: "a long day \(n)") }
    let year = try #require(
        LetterPayload.build(span: .year, today: insightsToday, habits: [habit], entries: entries, dayNotes: [], days: insightsZone))
    #expect(!year.shortened && year.counts.entries == 300 && year.counts.entryNotes == 300 && year.carriesNotes)
    #expect(year.json["period"]?.object?["months"] == .int(12))
    #expect(year.json["figures"]?.object?["habits"]?.array?.first?.object?["total"] == .string("300"))

    let bare = try #require(
        LetterPayload.build(
            span: .thisYear, today: insightsToday, habits: [habit], entries: entries, dayNotes: [], days: insightsZone, withNotes: false))
    #expect(!bare.carriesNotes && bare.counts.entryNotes == 0)
    #expect(bare.json["period"]?.object?["months"] == .string("thisYear"))
    let sent = String(decoding: JSON.encode(bare.json), as: UTF8.self)
    #expect(!sent.contains("a long day") && !sent.contains("Stressed"))

    let trimmed = try #require(
        LetterPayload.build(span: .year, today: insightsToday, habits: [habit], entries: entries, dayNotes: [], days: insightsZone, budget: 20_000))
    #expect(trimmed.shortened && trimmed.chars <= 20_000 && trimmed.from > year.from && trimmed.to == insightsToday)
    #expect(trimmed.counts.entries == Int64(trimmed.from.days(to: insightsToday) + 1))
}
