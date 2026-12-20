import CoachPhone
import Engine
import Store
import XCTest

@testable import Penchant

@MainActor final class PatternTalkTests: XCTestCase {
    // The journal holds its patterns weakly, so each test keeps its own.

    func context(_ journal: JournalModel) -> PhoneTierContext {
        PhoneTierContext(journal: journal, settings: SettingsModel(uid: "t", defaults: nil), navigator: Navigator())
    }

    func wine(_ journal: JournalModel) -> String { journal.activeHabits.first { $0.name == "Wine" }!.id }

    func words(_ blocks: [CoachBlock]) -> String {
        blocks.map { block -> String in
            switch block.kind {
            case .text(let s), .stat(let s), .notice(let s): s
            case .pattern(let p): p.alt
            default: ""
            }
        }.joined(separator: "\n").lowercased()
    }

    func offers(_ blocks: [CoachBlock]) -> Bool {
        blocks.contains { if case .pattern(.lookOffer) = $0.kind { true } else { false } }
    }

    func testTheThreeShapesReadWithTheirHabit() async {
        let journal = await PreviewJournal.model(.longHistory)
        let id = wine(journal)
        XCTAssertEqual(
            PatternAsk("does wine affect my sleep", journal: journal),
            .link(habitID: id, other: .measure("sleep", [.sleepAmount, .sleepTiming])))
        let vape = journal.activeHabits.first { $0.name == "Vape" }!.id
        XCTAssertEqual(PatternAsk("what leads to vaping", journal: journal), .leadsTo(habitID: vape))
        guard case .changed(let span?, let said)? = PatternAsk("what changed in october", journal: journal) else {
            return XCTFail("not read as a change")
        }
        XCTAssertEqual(said, "in October")
        XCTAssertEqual(span.lowerBound.month, 10)
        XCTAssertEqual(span.upperBound.day, 31)
        XCTAssertLessThanOrEqual(span.upperBound, journal.today)
        XCTAssertNil(PatternAsk("what leads to zeppelins", journal: journal))
        XCTAssertNil(PatternAsk("2 coffees", journal: journal))
    }

    /// While the model is gated the report holds no finding: the phone says so plainly and offers the deeper look.
    func testNoFindingSaysSoAndOffersTheDeeperLook() async {
        let journal = await PreviewJournal.model(.longHistory)
        let model = PatternsModel(report: InsightsReport(asOf: journal.today))
        journal.patterns = model
        let reply = await PhoneTier().answer("Does wine affect my sleep?", spoken: false, context: context(journal))
        XCTAssertNil(reply.handOff)
        XCTAssertTrue(reply.blocks.contains { $0.kind == .text("Patterns has nothing on wine and sleep yet.") })
        XCTAssertTrue(offers(reply.blocks))
        XCTAssertFalse(reply.blocks.contains { if case .pattern(.finding) = $0.kind { true } else { false } })
    }

    func testAFindingInTheReportIsShownAsItsCard() async {
        let journal = await PreviewJournal.model(.longHistory)
        let link = PatternsRenders.finding(wine(journal))
        let model = PatternsModel(report: InsightsReport(asOf: journal.today, patterns: [Pattern(id: "p", link: link, isNew: false)]))
        journal.patterns = model
        let reply = await PhoneTier().answer("does wine affect my sleep", spoken: false, context: context(journal))
        XCTAssertEqual(reply.blocks.map(\.kind), [.pattern(.finding(id: "p"))])
        let other = await PhoneTier().answer("does wine affect my mood", spoken: false, context: context(journal))
        XCTAssertFalse(other.blocks.contains { $0.kind == .pattern(.finding(id: "p")) })
    }

    /// "What leads to" gets the trigger shares, labelled, as the engine words them.
    func testWhatLeadsToGetsTheTriggerSharesAsDescriptions() async {
        let journal = await PreviewJournal.model(.longHistory)
        let id = wine(journal)
        let share = "Friends comes with 40% of entries: 12 of 30 in the last 90 days."
        let report = PhoneTierRenders.describing(
            InsightsReport(asOf: journal.today), [(id, "trigger:social.friends", share), (id, "hour:20", "Most at 20:00.")])
        XCTAssertEqual(report.descriptions.count, 2)
        let held1 = PatternsModel(report: report)
        journal.patterns = held1
        let reply = await PhoneTier().answer("what leads to wine?", spoken: false, context: context(journal))
        XCTAssertEqual(reply.blocks.map(\.kind), [.pattern(.description(share))])
        XCTAssertTrue(words(reply.blocks).hasPrefix(Description.label.lowercased()))

        let held2 = PatternsModel(report: InsightsReport(asOf: journal.today))
        journal.patterns = held2
        let none = await PhoneTier().answer("what leads to wine?", spoken: false, context: context(journal))
        XCTAssertTrue(offers(none.blocks))
    }

    func testWhatChangedShowsTheChangesAndMarkedDatesInTheMonth() async {
        let journal = await PreviewJournal.model(.longHistory)
        let today = journal.today
        let october = DayKey(year: today.month >= 10 ? today.year : today.year - 1, month: 10, day: 6)!
        let chapters = [
            Chapter(start: october.adding(days: -140), end: october.adding(days: -1), levels: [Chapter.Level(series: wine(journal), value: 2)]),
            Chapter(start: october, end: today, startRange: october.adding(days: -7)...october.adding(days: 7),
                    levels: [Chapter.Level(series: wine(journal), value: 1)]),
        ]
        let marker = DateMarker(id: "m", day: october.adding(days: 10), name: "New job")
        let held3 = PatternsModel(report: InsightsReport(asOf: today, changes: chapters), markers: [marker])
        journal.patterns = held3
        let reply = await PhoneTier().answer("What changed in October?", spoken: false, context: context(journal))
        let said = words(reply.blocks)
        XCTAssertTrue(said.contains("changed around"), said)
        XCTAssertTrue(said.contains("new job"), said)
        XCTAssertFalse(offers(reply.blocks))

        let quiet = await PhoneTier().answer("what changed in march", spoken: false, context: context(journal))
        XCTAssertTrue(quiet.blocks.contains { $0.kind == .text("Patterns shows no change in March.") })
        XCTAssertTrue(offers(quiet.blocks))
    }

    /// The phone's own lines claim no cause.
    func testNoAnswerUsesABannedWord() async {
        let journal = await PreviewJournal.model(.longHistory)
        let held4 = PatternsModel(report: InsightsReport(asOf: journal.today))
        journal.patterns = held4
        for said in ["does wine affect my sleep", "what leads to vaping", "what changed in october", "did anything change"] {
            let reply = await PhoneTier().answer(said, spoken: false, context: context(journal))
            let text = words(reply.blocks.filter { if case .text = $0.kind { true } else { false } })
            for banned in PatternWords.banned { XCTAssertFalse(text.contains(banned), "\(said): \(banned)") }
        }
    }

    func testLeftOutPassagesAreNamedInPlainWords() {
        let left = [
            LeftOut(kind: "section", reason: "number:12"), LeftOut(kind: "section", reason: "number"),
            LeftOut(kind: "toTest", reason: "quote"), LeftOut(kind: "section", reason: "something_new"),
        ]
        XCTAssertEqual(
            LeftOut.lines(left),
            [
                "2 sections left out: they gave a figure that wasn't sent.",
                "1 suggestion left out: it quoted words that aren't in your notes.",
                "1 section left out: it didn't match what was sent.",
            ])
        let wire: WireValue = .array([.object(["kind": .string("toTest"), "reason": .string("term:willpower")])])
        XCTAssertEqual(LeftOut.list(wire), [LeftOut(kind: "toTest", reason: "term")])
    }
}
