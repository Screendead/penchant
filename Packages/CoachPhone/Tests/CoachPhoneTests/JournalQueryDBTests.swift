import Foundation
import Testing

@testable import CoachPhone

private let now = Date(timeIntervalSince1970: 1_800_000_000)

private func db() throws -> JournalQueryDB {
    try JournalQueryDB(
        QueryJournal(
            habits: [QueryJournal.Habit(n: 1, name: "Coffee", unit: "cups", unitOne: "cup", archived: false, category: "drink")],
            entries: [
                QueryJournal.Entry(habit: 1, at: now.addingTimeInterval(-86_400), amount: 2, note: "long day", tags: ["work"]),
                QueryJournal.Entry(habit: 1, at: now, amount: 3),
            ],
            dayNotes: [QueryJournal.DayNote(day: "2027-01-14", text: "tired", tags: ["sleep"])],
            moods: [QueryJournal.Mood(at: now, family: "low", strength: 3, word: "flat")],
            timeZone: TimeZone(identifier: "Europe/London")!, now: now))
}

/// What leaves the device rests on these: a Claude-written query reads nothing of an unticked area.
@Test func eachUntickedAreaIsRefused() async throws {
    let db = try db()
    let probes: [(CoachArea, String)] = [
        (.habits, "SELECT amount FROM entries"),
        (.habits, "SELECT count(*) FROM habits"),
        (.notes, "SELECT note FROM entries"),
        (.notes, "SELECT text FROM day_notes"),
        (.notes, "SELECT tag FROM entry_tags"),
        (.notes, "SELECT count(*) FROM day_note_tags"),
        (.mood, "SELECT family FROM moods"),
        (.mood, "SELECT count(*) FROM moods"),
    ]
    for (area, sql) in probes {
        let others = Set(CoachArea.allCases).subtracting([area])
        let refused = await db.run(sql, areas: others)
        #expect(refused.refused == "area", "\(sql)")
        #expect(refused.table == nil)
        let allowed = await db.run(sql, areas: [area])
        #expect(allowed.refused == nil, "\(sql)")
        #expect(allowed.areas == [area])
    }
}

@Test func onlyOneReadOnlyStatementRuns() async throws {
    let db = try db()
    let all = Set(CoachArea.allCases)
    for sql in [
        "DELETE FROM entries", "SELECT 1; DELETE FROM entries", "PRAGMA table_info(entries)",
        "SELECT * FROM sqlite_master", "SELECT * FROM pragma_table_info('entries')", "SELECT randomblob(10)",
        "EXPLAIN SELECT 1", "WITH x AS (SELECT 1) DELETE FROM entries",
    ] {
        let run = await db.run(sql, areas: all)
        #expect(run.table == nil, "\(sql)")
    }
    let ok = await db.run(
        "SELECT d.day, coalesce(sum(e.amount), 0) AS cups FROM days d LEFT JOIN entries e ON e.day = d.day GROUP BY d.day",
        areas: [.habits])
    #expect(ok.refused == nil)
    #expect(ok.table?.rows.last?.last == .real(3))
}

@Test func aRunawayQueryStopsInTime() async throws {
    let db = try db()
    let started = Date()
    let run = await db.run(
        "WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n) SELECT count(*) FROM n", areas: [])
    #expect(run.refused == "too_slow")
    #expect(Date().timeIntervalSince(started) < 1)
}
