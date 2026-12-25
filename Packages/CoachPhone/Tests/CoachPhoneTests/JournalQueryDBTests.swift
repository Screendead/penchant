import Foundation
import Testing

@testable import CoachPhone

private let now = Date(timeIntervalSince1970: 1_800_000_000)

private func db() throws -> JournalQueryDB {
    try JournalQueryDB(
        QueryJournal(
            habits: [QueryJournal.Habit(n: 1, name: "Coffee", unit: "cups", unitOne: "cup", archived: false, category: "drink", price: 3.5, currency: "GBP")],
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

@Test func whatWasSpentIsCounted() async throws {
    let run = try await db().run("SELECT printf('£%.2f', sum(e.amount * h.price)) FROM entries e JOIN habits h ON h.n = e.habit", areas: [.habits])
    #expect(run.table?.rows == [[.text("£17.50")]])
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

/// Wine (n 1) and Beer (n 2): November 12 and 6, December to the 19th 14 and 7, one a day at 19:00 London.
private func drinks() throws -> JournalQueryDB {
    let zone = TimeZone(identifier: "Europe/London")!
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    func at(_ month: Int, _ day: Int) -> Date { calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: 19))! }
    var entries: [QueryJournal.Entry] = []
    for (month, wine, beer) in [(11, 12, 6), (12, 14, 7)] {
        entries += (1...wine).map { QueryJournal.Entry(habit: 1, at: at(month, $0), amount: 1, note: "with dinner") }
        entries += (1...beer).map { QueryJournal.Entry(habit: 2, at: at(month, $0), amount: 1) }
    }
    return try JournalQueryDB(
        QueryJournal(
            habits: [
                QueryJournal.Habit(n: 1, name: "Wine", unit: "glasses", unitOne: "glass", archived: false, category: "drinks"),
                QueryJournal.Habit(n: 2, name: "Beer", unit: "pints", unitOne: "pint", archived: false, category: "drinks"),
            ],
            entries: entries, timeZone: zone, now: calendar.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 21))!))
}

/// The queries `ask`'s prompt (functions/coach_turn/abilities.js) invites, on Habits alone.
@Test func theAskPromptsQueriesRun() async throws {
    let db = try drinks()
    let byName = await db.run(
        """
        WITH t AS (SELECT max(day) AS today FROM days)
        SELECT h.name, e.month, sum(e.amount) AS drinks
        FROM entries e JOIN habits h ON h.n = e.habit, t
        WHERE e.month IN (substr(t.today, 1, 7), strftime('%Y-%m', t.today, 'start of month', '-1 month'))
        GROUP BY h.name, e.month ORDER BY h.name, e.month;
        """, areas: [.habits])
    #expect(byName.refused == nil)
    #expect(byName.table?.columns == ["name", "month", "drinks"])
    #expect(byName.table?.rows == [
        [.text("Beer"), .text("2026-11"), .real(6)], [.text("Beer"), .text("2026-12"), .real(7)],
        [.text("Wine"), .text("2026-11"), .real(12)], [.text("Wine"), .text("2026-12"), .real(14)],
    ])

    let toDate = await db.run(
        """
        SELECT CASE WHEN e.day >= date((SELECT max(day) FROM days), 'start of month') THEN 'this month'
          ELSE 'last month' END AS span, count(*) AS drinks
        FROM entries e
        WHERE e.day >= date((SELECT max(day) FROM days), 'start of month', '-1 month')
          AND e.day <= (SELECT max(day) FROM days)
          AND (e.day >= date((SELECT max(day) FROM days), 'start of month')
            OR e.day <= date((SELECT max(day) FROM days), '-1 month'))
        GROUP BY span ORDER BY span
        """, areas: [.habits])
    #expect(toDate.refused == nil)
    #expect(toDate.table?.rows == [[.text("last month"), .int(18)], [.text("this month"), .int(21)]])

    let daily = await db.run(
        """
        SELECT d.day, coalesce(sum(e.amount), 0) AS drinks FROM days d
        LEFT JOIN entries e ON e.day = d.day AND e.habit = (SELECT n FROM habits WHERE name = 'Wine')
        WHERE d.month = '2026-12' GROUP BY d.day ORDER BY d.day
        """, areas: [.habits])
    #expect(daily.refused == nil)
    #expect(daily.table?.rows.count == 19)
}

/// A refused query says why in a code the model can act on, and never in SQLite's words.
@Test func aRefusalCarriesItsCode() async throws {
    let db = try drinks()
    let cases: [(String, String)] = [
        ("SELECT sum(quantity) FROM entries", "no_such_column"),
        ("SELECT count(*) FROM logs", "no_such_table"),
        ("SELECT randomblob(4) FROM entries", "function"),
        ("SELECT nosuch(amount) FROM entries", "function"),
        ("SELECT * FROM entries", "area"),
        ("SELECT amount FROM entries WHERE", "syntax"),
        ("UPDATE entries SET amount = 0", "not_read_only"),
    ]
    for (sql, code) in cases {
        let run = await db.run(sql, areas: [.habits])
        #expect(run.refused == code, "\(sql)")
    }
}

@Test func mealsSessionsAndWeightsEachNeedTheirOwnTick() async throws {
    let at = Date(timeIntervalSince1970: 1_766_000_000)
    var journal = QueryJournal(habits: [], entries: [], timeZone: TimeZone(identifier: "Europe/London")!, now: at)
    journal.meals = [
        .init(at: at, text: "Eggs", items: [
            .init(name: "Eggs", amount: 2, unit: "serving", figures: ["kcal": 150, "proteinG": 13]),
            .init(name: "Tea", amount: 1, unit: "serving", figures: [:]),
        ])
    ]
    journal.sessions = [.init(at: at, title: "Strength A", kind: "strength", outcome: "done", minutes: 40, effort: 14, sets: [.init(exercise: "Goblet squat", reps: 12, kg: 16, seconds: nil)])]
    journal.weights = [.init(at: at, kg: 84.2, waistCm: nil)]
    let db = try JournalQueryDB(journal)
    let queries: [(String, CoachArea, QueryCell)] = [
        ("SELECT protein FROM meals", .food, .real(13)), ("SELECT count(*) FROM meal_items", .food, .int(2)),
        ("SELECT title FROM sessions", .training, .text("Strength A")), ("SELECT max(kg) FROM sets WHERE exercise = 'Goblet squat'", .training, .real(16)),
        ("SELECT kg FROM weights", .health, .real(84.2)),
    ]
    for (sql, area, cell) in queries {
        #expect(await db.run(sql, areas: Set(CoachArea.allCases).subtracting([area])).refused == "area", "\(sql)")
        let run = await db.run(sql, areas: [area])
        #expect(run.table?.rows.first?.first == cell, "\(sql)")
        #expect(run.areas == [area])
    }
}
