import Actions
import CoachPhone
import Engine
import Store
import XCTest

@testable import Penchant

@MainActor final class ThreadCodingTests: XCTestCase {
    private let day = DayKey(year: 2026, month: 12, day: 18)!
    private let at = Date(timeIntervalSince1970: 1_797_000_000)

    /// One of every `CoachBlock.Kind`; the switch below fails to compile when a kind is added and not listed.
    private var every: [CoachBlock.Kind] {
        [
            .text("had two coffees"),
            .receipt(words: "Logged 2 coffees.", undo: "tok-1", refused: false),
            .review(
                heard: "two coffees and a mood of 3",
                items: [
                    ReviewItem(id: "r1", kind: .entry(EntryLog.Input(habitId: "h1", quantity: 2, at: at)), ticked: true, line: "2 coffees"),
                    ReviewItem(id: "r2", kind: .mood(MoodNew.Input(family: "calm", word: "settled")), ticked: false, line: "Settled"),
                    ReviewItem(id: "r3", kind: .weight(WeightLog.Input(value: 80, unit: .kilograms)), ticked: true, line: "80 kg"),
                    ReviewItem(id: "r4", kind: .unread("flat white", pick: "flat"), ticked: false, line: "flat white", learn: "flat"),
                ]),
            .moodWheel(said: 3, outOf: 5),
            .confirm(.settings(SettingProposal(key: .checkInPace, value: .name("off"), line: "Check-ins: once a day → off"))),
            .confirm(
                .action(
                    ActionProposal(
                        action: ProposedAction(tool: "marker.remove", input: .object(["markerId": .string("m1")])),
                        line: "Remove New job, 12 Nov?", button: "Remove"))),
            .link(label: "Open Thursday", target: .day(day), button: false),
            .link(label: "Your plan", target: .route(.foodDay(day)), button: true),
            .stat("3 vapes today. Usually 4 by now."),
            .replies(["Yes", "Not now"]),
            .flow(label: "Log a meal", route: .meal(day: day)),
            .checkIn(promptID: "p1", closesAt: at),
            .day(day),
            .needs,
            .guide(title: "Log a weight", body: "Tap Log, then Weight.", target: .place(.today)),
            .notice("No connection."),
            .consent,
            .gate(.verify),
            .gate(.area([.mood, .habits], messageID: "m1")),
            .gate(.spent(returns: at, messageID: "m1")),
            .gate(.failed(Reason.allCases[0], messageID: "m1")),
            .clarify(question: "Did you mean", options: [Ability.allCases[0]], messageID: "m1"),
            .chart(ChartSpec(series: [.init(.habit, id: "h1")], rangeDays: 28)),
            .table(AnswerTable(columns: ["Day", "Drinks"], rows: [["Mon", "2"]], opens: [.day(day)])),
            .note(NoteRef(day: day, entryID: nil, quote: "A long day.")),
            .question(FollowUp(note: NoteRef(day: nil, entryID: "e1", quote: "Tired"), question: "What made it?", answer: nil)),
            .meal(id: "meal-1"),
            .aim,
            .planPreview(weekStart: day),
            .sessionPreview(ref: "2026-12-18#0"),
            .progress,
            .medal(id: "pb-goblet-squat", detail: "Goblet squat, 12 reps at 20 kg"),
            .medal(id: "sessions-10", detail: nil),
            .pattern(.finding(id: "p1")),
            .pattern(.reading(headline: "Vapes cluster after 20:00.", body: "512 of 1204.")),
            .pattern(.description("Vape: 41% tagged after work.")),
            .pattern(.letter(id: "l1")),
            .pattern(.week(day)),
            .pattern(.year(2026)),
            .pattern(.lookOffer(question: "why winter?", messageID: "m1")),
        ]
    }

    func testEveryBlockKindComesBackFromTheEnvelope() throws {
        for kind in every {
            switch kind {
            case .text, .receipt, .review, .moodWheel, .confirm, .link, .stat, .replies, .flow, .checkIn, .day, .needs,
                .guide, .notice, .consent, .gate, .clarify, .chart, .table, .note, .question, .meal, .aim, .planPreview,
                .sessionPreview, .progress, .medal, .pattern:
                break
            }
            let block = CoachBlock(kind, id: "b1", change: .route(.habit(id: "h1")))
            let stored = ThreadCoding.block(block)
            XCTAssertFalse(stored.alt.isEmpty, "\(stored.type) has an alt sentence")
            let back = try XCTUnwrap(ThreadCoding.block(stored), stored.type)
            XCTAssertEqual(back, block, stored.type)
        }
    }

    func testAMessageComesBackThroughItsJSON() throws {
        let m = CoachMessage(
            id: "m2", from: .coach, at: at, blocks: every.prefix(ThreadMessage.maxBlocks).map { CoachBlock($0) },
            answeredBy: .claude(Ability.allCases[0]), read: ReadLine(areas: [.habits], counts: [ReadCount(.habits, "28 days")]),
            answers: "m1")
        let text = try XCTUnwrap(ThreadCoding.text(of: m))
        let o = try XCTUnwrap(try JSON.decode(Data(text.utf8)).object)
        let back = try XCTUnwrap(ThreadCoding.message(try XCTUnwrap(ThreadMessage.read(o)), id: m.id, at: at))
        XCTAssertEqual(back, m)
    }

    /// Stored flat, a moment's week or year sits under `ref`, so the block keeps its own id through the JSON.
    func testAMomentKeepsItsIDThroughTheJSON() throws {
        let blocks = [CoachBlock(.pattern(.week(day)), id: "b1"), CoachBlock(.pattern(.year(2026)), id: "b2")]
        let m = CoachMessage(id: "m3", from: .coach, at: at, blocks: blocks, answeredBy: .claude(.talk), answers: "m1")
        let text = try XCTUnwrap(ThreadCoding.text(of: m))
        let o = try XCTUnwrap(try JSON.decode(Data(text.utf8)).object)
        let back = try XCTUnwrap(ThreadCoding.message(try XCTUnwrap(ThreadMessage.read(o)), id: m.id, at: at))
        XCTAssertEqual(back.blocks, blocks)
    }

    /// A moment stored before `ref` wrote its week or year as `id`, over the block's own.
    func testAMomentStoredWithItsWeekAsIDStillReads() {
        let week = ThreadCoding.block(
            ThreadMessage.Block(type: "moment", id: day.text, alt: "The week.", fields: JSONObject(["kind": .string("week card")])))
        XCTAssertEqual(week?.kind, .pattern(.week(day)))
        let year = ThreadCoding.block(
            ThreadMessage.Block(type: "moment", id: "2025", alt: "Your 2025.", fields: JSONObject(["kind": .string("year card")])))
        XCTAssertEqual(year?.kind, .pattern(.year(2025)))
    }

    func testAMomentOnTheWireReadsRef() throws {
        let json = #"{"type":"moment","id":"b4","alt":"The week.","kind":"week card","ref":"2026-12-14"}"#
        let wire = try JSONDecoder().decode(WireBlock.self, from: Data(json.utf8))
        let block = try XCTUnwrap(PatternBlock.block(wire))
        XCTAssertEqual(block.id, "b4")
        XCTAssertEqual(block.kind, .pattern(.week(DayKey(year: 2026, month: 12, day: 14)!)))
    }

    func testAnUnknownBlockShowsItsAlt() {
        let b = ThreadCoding.block(ThreadMessage.Block(type: "photo", id: "b9", alt: "Dinner photo, Tuesday."))
        XCTAssertEqual(b?.kind, .text("Dinner photo, Tuesday."))
        XCTAssertNil(ThreadCoding.block(ThreadMessage.Block(type: "photo", id: "b9", alt: "")))
    }

    func testALabelFlowLinkFallsBackToItsLabel() {
        let stored = ThreadCoding.block(CoachBlock(.flow(label: "Read a label", route: .label(.food)), id: "b1"))
        XCTAssertEqual(ThreadCoding.block(stored)?.kind, .text("Read a label"))
    }

    func testRestoreSortsByTimeAndKeepsWhatIsShown() async {
        let journal = await PreviewJournal.model()
        let conversation = ConversationModel(
            journal: journal, settings: SettingsModel(uid: journal.uid, defaults: nil), navigator: Navigator())
        let now = conversation.append(.person, [CoachBlock(.text("now"))])
        let old = CoachMessage(id: "old", from: .person, at: .distantPast, blocks: [CoachBlock(.text("before"))])
        let again = CoachMessage(id: now, from: .person, at: .distantPast, blocks: [CoachBlock(.text("other"))])
        conversation.restore([old, again])
        XCTAssertEqual(conversation.messages.map(\.id), ["old", now])
        XCTAssertEqual(conversation.words(of: now), "now")
    }
}

@MainActor final class ThreadStoreTests: XCTestCase {
    private func until(_ done: () async -> Bool) async {
        for _ in 0..<100 where !(await done()) { try? await Task.sleep(for: .milliseconds(50)) }
    }

    func testTheConversationIsBackAfterARelaunch() async throws {
        let journal = await PreviewJournal.model()
        func open() -> ConversationModel {
            let c = ConversationModel(journal: journal, settings: SettingsModel(uid: journal.uid, defaults: nil), navigator: Navigator())
            ThreadStore.attach(c, journal)
            return c
        }
        let first = open()
        try? await Task.sleep(for: .milliseconds(300))
        let asked = first.append(.person, [CoachBlock(.text("had two coffees"))])
        let receipt = CoachBlock(.receipt(words: "Logged 2 coffees.", undo: nil, refused: false))
        first.append(.coach, [receipt], answers: asked)
        await until { (try? await journal.runner.journal.record(.coachThread, id: asked)) != nil }
        first.replace(receipt.id, with: .receipt(words: "Undone: Logged 2 coffees.", undo: nil, refused: false))
        try? await Task.sleep(for: .milliseconds(300))

        let second = open()
        await until { second.messages.count == 2 }
        XCTAssertEqual(second.messages.map(\.id), first.messages.map(\.id))
        XCTAssertEqual(second.words(of: asked), "had two coffees")
        XCTAssertEqual(second.messages.last?.blocks.first?.kind, .receipt(words: "Undone: Logged 2 coffees.", undo: nil, refused: false))
        XCTAssertEqual(second.messages.last?.answers, asked)
    }
}
