import CoachPhone
import Engine
import XCTest

@testable import Penchant

@MainActor final class ConversationKeepTests: XCTestCase {
    private func open(
        transport: any CoachTransport = ScriptedCoachTransport()
    ) async -> (JournalModel, ConversationModel, CoachCenter) {
        let journal = await PreviewJournal.model()
        let conversation = ConversationModel(
            journal: journal, settings: SettingsModel(uid: journal.uid, defaults: nil), navigator: Navigator())
        let coach = CoachCenter(
            journal: journal, transport: transport, consent: DeviceConsentStore(uid: journal.uid, defaults: nil))
        conversation.coach = coach
        coach.consent.enable()
        return (journal, conversation, coach)
    }

    func testAWaitingFileFromBeforeTheAllowanceStillOpens() throws {
        let old = #"[{"id":"m1","text":"why are my Thursdays so heavy?","since":786000000}]"#
        let kept = try JSONDecoder().decode([KeptMessage].self, from: Data(old.utf8))
        XCTAssertEqual(kept.map(\.id), ["m1"])
        XCTAssertNil(kept.first?.until)
    }

    func testAKeptMessageWaitsForItsTimeThenSends() async throws {
        let (journal, conversation, coach) = await open()
        let asked = conversation.append(.person, [CoachBlock(.text("why are my Thursdays so heavy?"))])
        let back = journal.clock().addingTimeInterval(3600)

        conversation.keep(asked, until: back)
        XCTAssertEqual(coach.kept.first?.until, back)
        XCTAssertEqual(conversation.nextKept, back)
        XCTAssertFalse(conversation.keptDue)
        await conversation.sendWaiting(asked)
        XCTAssertFalse(conversation.messages.contains { $0.answers == asked })

        conversation.keep(asked, until: journal.clock().addingTimeInterval(-1))
        XCTAssertTrue(conversation.keptDue)
        await conversation.sendKept()
        XCTAssertTrue(conversation.messages.contains { $0.answers == asked && $0.answeredBy != .phone })
        XCTAssertTrue(conversation.waiting.isEmpty)
        XCTAssertTrue(coach.kept.isEmpty)
    }

    func testDiscardForgetsTheAllowanceTime() async throws {
        let (journal, conversation, coach) = await open()
        let asked = conversation.append(.person, [CoachBlock(.text("why are my Thursdays so heavy?"))])
        conversation.keep(asked, until: journal.clock().addingTimeInterval(3600))
        conversation.discardWaiting(asked)
        XCTAssertNil(conversation.messages.first?.keptUntil)
        XCTAssertNil(conversation.nextKept)
        XCTAssertTrue(coach.kept.isEmpty)
    }

    func testAFailedResendKeepsTheFirstTimeTheMessageWasKept() async throws {
        let (journal, conversation, _) = await open(transport: ScriptedCoachTransport(failures: [.offline, .offline]))
        let first = journal.clock().addingTimeInterval(-5 * 60)
        let asked = conversation.append(
            .person, [CoachBlock(.text("why are my Thursdays so heavy?"))], waitingSince: first)

        await conversation.sendWaiting(asked)

        XCTAssertEqual(conversation.messages.first { $0.id == asked }?.waitingSince, first)
    }

    func testConsentReachesTheNeeds() async throws {
        let (journal, _, coach) = await open()
        let record = try XCTUnwrap(coach.consent.record)
        XCTAssertEqual(journal.account.consentGivenAt, CoachCenter.givenAt(record))
        coach.consent.withdraw()
        XCTAssertNil(journal.account.consentGivenAt)
    }

    func testAPhoneReplyNamesTheMessageItAnswers() async throws {
        let (_, conversation, _) = await open()
        await conversation.send("turn off check-ins")
        let asked = try XCTUnwrap(conversation.messages.first { $0.from == .person })
        XCTAssertTrue(conversation.messages.contains { $0.from == .coach && $0.answers == asked.id })
    }

    /// The phone sends the question unrouted; the server's router picks ask. Its queries must run on the phone's
    /// ask side, not the general coach's, and its chart block must reach the reply.
    func testAnUnroutedQuestionRoutedToAskRunsItsQueriesAndShowsItsChart() async throws {
        let ask: ScriptedCoachTransport.Script = { request in
            if request.round == 0 {
                let query = WireValue.object(["id": .string("q1"), "sql": .string("SELECT count(*) AS n FROM entries")])
                return [
                    .status(.routing, detail: nil),
                    .need(
                        tools: [ToolCall(id: "t1", tool: "run_queries", input: .object(["queries": .array([query])]))],
                        carry: "c1", ability: .ask),
                ]
            }
            let spec = WireValue.object([
                "series": .array([.object(["habit": .number(1), "measure": .string("count")])]),
                "range": .string("30d"), "view": .string("line"),
            ])
            let chart = WireBlock(type: "chart", id: "b1", alt: "Coffee over 30 days", fields: .object(["spec": spec]))
            return [.done(TurnDone(reply: Reply(text: "", blocks: [chart]), ability: .ask))]
        }
        // An unrouted request plays `talk`'s script, standing in for the server's router.
        let transport = ScriptedCoachTransport(scripts: [.talk: ask, .ask: ask])
        let (_, conversation, _) = await open(transport: transport)
        let asked = conversation.append(.person, [CoachBlock(.text("how many coffees this month?"))])

        await conversation.askClaude(asked)

        XCTAssertEqual(transport.requests.map(\.ability), [nil, .ask])
        let result = try XCTUnwrap(transport.requests.last?.toolResults.first)
        XCTAssertNil(result.refused)
        let reply = try XCTUnwrap(conversation.messages.first { $0.answers == asked && $0.from == .coach })
        XCTAssertEqual(reply.answeredBy, .claude(.ask))
        XCTAssertTrue(reply.blocks.contains { if case .chart = $0.kind { true } else { false } })
    }

    func testAStatusLineKeepsItsDetail() async throws {
        let transport = ScriptedCoachTransport(
            scripts: [.talk: { _ in [.status(.reading, detail: "Reading the buying guide")] }], holds: true)
        let (_, conversation, _) = await open(transport: transport)
        let asked = conversation.append(.person, [CoachBlock(.text("why are my Thursdays so heavy?"))])
        let turn = Task { await conversation.askClaude(asked, ability: .talk) }
        for _ in 0..<100 where conversation.working?.details.isEmpty != false {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(conversation.working?.stages, [.reading])
        XCTAssertEqual(conversation.working?.details, ["Reading the buying guide"])
        conversation.stop()
        _ = await turn.value
    }
}
