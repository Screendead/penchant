import CoachPhone
import XCTest

@testable import Penchant

@MainActor final class HistoryTalkTests: XCTestCase {
    func context(_ journal: JournalModel) -> PhoneTierContext {
        PhoneTierContext(journal: journal, settings: SettingsModel(uid: "t", defaults: nil), navigator: Navigator())
    }

    func testOnlyAnExplicitWordSearchIsSearchedOnThePhone() {
        XCTAssertEqual(PhoneTier.searchQuery("when did i last write about work"), "work")
        XCTAssertEqual(PhoneTier.searchQuery("search my notes for sam's"), "sam's")
        XCTAssertNil(PhoneTier.searchQuery("find where i felt trapped"))
        XCTAssertNil(PhoneTier.searchQuery("2 coffees"))
        XCTAssertNil(PhoneTier.searchQuery("search for"))
    }

    /// The search runs on the phone: the answer is a phone reply, never handed to Claude, and its rows open the note.
    func testSearchingByWordsAnswersWithATableOfNotes() async throws {
        let journal = await PreviewJournal.model(.longHistory)
        let reply = await PhoneTier().answer("When did I last write about work?", spoken: false, context: context(journal))
        XCTAssertNil(reply.handOff)
        let table = try XCTUnwrap(reply.blocks.lazy.compactMap { if case .table(let t) = $0.kind { t } else { nil } }.first)
        XCTAssertFalse(table.rows.isEmpty)
        XCTAssertTrue(table.rows.allSatisfy { $0[1].localizedCaseInsensitiveContains("work") })
        XCTAssertTrue(table.opens.allSatisfy { $0 != nil })

        let none = await PhoneTier().answer("search my notes for zeppelins", spoken: false, context: context(journal))
        XCTAssertNil(none.handOff)
        XCTAssertTrue(none.blocks.contains { $0.kind == .text("Nothing you wrote mentions “zeppelins”.") })
    }

    /// A pretend coffee is counted in the sentence and never logged.
    func testWhatIfIsAnsweredOnThePhoneAndSavesNothing() async {
        let journal = await PreviewJournal.model(.longHistory)
        let before = journal.entries.count
        let reply = await PhoneTier().answer(
            "If I have a coffee at 3, what's still in me at bedtime?", spoken: false, context: context(journal))
        XCTAssertNil(reply.handOff)
        XCTAssertEqual(journal.entries.count, before)
        XCTAssertTrue(reply.blocks.contains { if case .stat(let s) = $0.kind { s.contains("caffeine") } else { false } })
        XCTAssertTrue(reply.blocks.contains { $0.kind == .link(label: "What's still in you", target: .route(.stillInYou), button: true) })

        let logged = await PhoneTier().answer("2 coffees at bedtime", spoken: false, context: context(journal))
        XCTAssertFalse(logged.blocks.contains { $0.kind == .link(label: "What's still in you", target: .route(.stillInYou), button: true) })
    }

    func testABareHourIsTheNextTimeItComesRound() {
        let utc = TimeZone(identifier: "UTC")!
        let now = ISO8601DateFormatter().date(from: "2026-12-20T10:00:00Z")!
        let at3 = PhoneTier.pretendTime("if i have a coffee at 3", now: now, timeZone: utc)
        XCTAssertEqual(ISO8601DateFormatter().string(from: at3), "2026-12-20T15:00:00Z")
        let at9am = PhoneTier.pretendTime("if i have a coffee at 9am", now: now, timeZone: utc)
        XCTAssertEqual(ISO8601DateFormatter().string(from: at9am), "2026-12-20T09:00:00Z")
        XCTAssertEqual(PhoneTier.pretendTime("if i have a coffee", now: now, timeZone: utc), now)
    }

    func testAReportIsStartedPresetToTheHabitNamed() async throws {
        let journal = await PreviewJournal.model(.threeHabits)
        let wine = try XCTUnwrap(journal.habits.first { $0.name == "Wine" })
        let reply = await PhoneTier().answer("Make a report on wine for my GP", spoken: false, context: context(journal))
        guard case .flow(_, let route)? = reply.blocks.first?.kind else { return XCTFail("\(reply.blocks)") }
        XCTAssertEqual(route, .report(habitID: wine.id))
    }
}
