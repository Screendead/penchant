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

        let parts = await GeneralCoach.talkParts(journal: journal)
        XCTAssertEqual(Set(parts.keys), ["habits", "markers", "descriptions"])
        XCTAssertEqual(parts["habits"]?.value["habits"]?.array?.first?["id"], .string(habit.id))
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

    func testAMarkProposedInTalkLandsWithUndoAndAnUnknownOneIsRefused() async {
        let journal = await PreviewJournal.model(.longHistory)
        let model = PatternsModel(records: JournalLookBackRecords(journal: journal))
        journal.patterns = model
        let mark = ProposedAction(
            tool: "marker.add", input: .object(["day": .string(journal.today.text), "name": .string("New job")]))
        let gone = ProposedAction(tool: "marker.remove", input: .object(["markerId": .string("nope")]))
        let run = await GeneralCoach.runPatternActions([mark, gone], journal: journal)
        XCTAssertEqual(run.receipts.map(\.kind), [
            .receipt(words: "Marked New job.", undo: run.undo(0), refused: false),
            .receipt(words: run.words(1), undo: nil, refused: true),
        ])
        XCTAssertNotNil(run.undo(0))
        XCTAssertTrue(model.markers.contains { $0.name == "New job" })

        let settings = SettingsModel(uid: "t", defaults: nil)
        let blocks = GeneralCoach.blocks(Reply(text: "Done.", actions: [mark]), messageID: "m", journal: journal, settings: settings, ran: run)
        XCTAssertEqual(blocks.filter { if case .receipt = $0.kind { true } else { false } }.count, 2)
    }

    /// Removing deletes what the person made, so a proposed removal waits for the card's tap.
    func testARemovalProposedInTalkWaitsForItsTap() async throws {
        let journal = await PreviewJournal.model(.longHistory)
        let model = PatternsModel(records: JournalLookBackRecords(journal: journal))
        journal.patterns = model
        let mark = ProposedAction(
            tool: "marker.add", input: .object(["day": .string(journal.today.text), "name": .string("New job")]))
        _ = await GeneralCoach.runPatternActions([mark], journal: journal)
        let id = try XCTUnwrap(model.markers.first { $0.name == "New job" }?.id)

        let remove = ProposedAction(tool: "marker.remove", input: .object(["markerId": .string(id)]))
        let run = await GeneralCoach.runPatternActions([remove], journal: journal)
        let line = "Remove New job, \(journal.dayWords(journal.today))?"
        XCTAssertEqual(run.receipts.map(\.kind), [.confirm(.action(ActionProposal(action: remove, line: line, button: "Remove")))])
        await model.loadRecords()
        XCTAssertTrue(model.markers.contains { $0.id == id })
    }

    private func ms(_ d: Date) -> Int64 { Int64(d.timeIntervalSince1970 * 1000) }
}

extension GeneralCoach.PatternRun {
    fileprivate func undo(_ i: Int) -> String? {
        if case .receipt(_, let undo, _) = receipts[i].kind { undo } else { nil }
    }

    fileprivate func words(_ i: Int) -> String {
        if case .receipt(let words, _, _) = receipts[i].kind { words } else { "" }
    }
}
