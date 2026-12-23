import CoachPhone
import Engine
import Store
import XCTest

@testable import Penchant

/// The parts a talk turn sends for `patterns1`, in the server's shapes (`functions/coach_turn/patterns.test.js`), and
/// its three actions applied from a reply.
@MainActor final class PatternPartsTests: XCTestCase {
    func testATalkTurnSendsEachHabitsIDAndThePatternParts() async throws {
        let journal = await PreviewJournal.model(.longHistory)
        let habit = try XCTUnwrap(journal.habits.first)
        let marker = DateMarker(id: "m1", day: journal.today.adding(days: -30), name: "New job")
        let tagged = Description(
            habitID: habit.id, kind: .triggerShare("work"), sliceEntries: 12, entries: 30, text: "Work comes with 40% of entries.")
        let weekday = Description(
            habitID: habit.id, kind: .busiestWeekday(4), sliceEntries: 12, entries: 30, text: "Most entries fall on Fridays.")
        let model = PatternsModel(report: InsightsReport(asOf: journal.today, descriptions: [tagged, weekday]), markers: [marker])
        journal.patterns = model

        let parts = await PatternParts.all(journal)
        XCTAssertTrue(Set(parts.keys).isSuperset(of: ["markers", "descriptions"]))
        XCTAssertNil(parts["findings"])
        XCTAssertEqual(
            parts["markers"]?.value,
            .array([.object(["id": .string("m1"), "day": .string(marker.day), "name": .string("New job")])]))

        let described = try XCTUnwrap(parts["descriptions"])
        XCTAssertEqual(described.area, .habits)
        XCTAssertEqual(described.value.array?.first?["text"], .string("\(habit.name). Work comes with 40% of entries."))
        XCTAssertEqual(described.sendable(under: [.habits])?.value.array?.map { $0["id"] }, [.string("d2")])
        XCTAssertEqual(described.sendable(under: [.habits, .notes])?.value.array?.count, 2)
        XCTAssertNil(described.sendable(under: [.notes]))
    }

    func testLettersGoAsTheirDays() {
        let journal = DayModel(timeZone: TimeZone(identifier: "Europe/London")!)
        let from = DayKey(year: 2026, month: 1, day: 1)!
        let to = DayKey(year: 2026, month: 12, day: 19)!
        let letter = SavedLetter(
            id: "l1", writtenAtMs: 0, fromMs: ms(journal.start(of: from)), toMs: ms(journal.start(of: to)) + 3_600_000,
            shortened: false, counts: LetterCounts(entries: 1, entryNotes: 0, dayNotes: 0, followUps: 0, leftOut: 0),
            sections: [], toTest: [], withheld: 0)
        let part = PatternParts.letters([letter], days: journal)
        XCTAssertEqual(
            part?.value, .array([.object(["id": .string("l1"), "from": .string("2026-01-01"), "to": .string("2026-12-19")])]))
        XCTAssertNil(PatternParts.letters([], days: journal))
    }

    private func ms(_ d: Date) -> Int64 { Int64(d.timeIntervalSince1970 * 1000) }
}
