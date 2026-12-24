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

    private func has(_ conversation: ConversationModel, _ test: (CoachBlock.Kind) -> Bool) -> Bool {
        conversation.messages.last?.blocks.contains { test($0.kind) } == true
    }
    private func isReceipt(_ kind: CoachBlock.Kind) -> Bool { if case .receipt(_, .some, false) = kind { true } else { false } }
    private func isCard(_ kind: CoachBlock.Kind) -> Bool {
        switch kind {
        case .review, .gate, .consent, .clarify: true
        default: false
        }
    }

    /// A drink the phone can read is logged whether or not Claude can be asked for its food, with no word about Claude.
    func testADrinkIsLoggedWhenClaudeCannotBeAsked() async throws {
        let down = ScriptedCoachTransport(failures: Array(repeating: .broken, count: 3)), idle = ScriptedCoachTransport()
        let cases: [(ScriptedCoachTransport, Set<CoachArea>)] = [(down, Set(CoachArea.allCases)), (idle, [.habits])]
        for (transport, areas) in cases {
            let (journal, conversation, coach) = await open(transport: transport)
            coach.consent.save(areas)
            let before = journal.entries.count
            await conversation.send("a glass of wine")
            for _ in 0..<100 where journal.entries.count == before { try await Task.sleep(for: .milliseconds(20)) }
            XCTAssertEqual(journal.entries.count, before + 1)
            XCTAssertTrue(has(conversation, isReceipt))
            XCTAssertFalse(has(conversation, isCard))
            XCTAssertTrue(conversation.waiting.isEmpty)
        }
        XCTAssertTrue(idle.requests.isEmpty, "with Food not ticked the words stay on the phone")
    }

    /// The script reads two coffees whatever was said: saved at once when the phone read the same, a card when it did not.
    func testWhatThePhoneAndClaudeBothReadIsNotAskedAbout() async throws {
        let (_, conversation, _) = await open()
        await conversation.send("2 coffees")
        XCTAssertTrue(has(conversation, isReceipt))
        XCTAssertFalse(has(conversation, isCard))
        await conversation.send("3 coffees")
        XCTAssertFalse(has(conversation, isReceipt))
        XCTAssertTrue(has(conversation, isCard))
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

    /// A failure is over once its message is asked again, and the consent card once the consent is given: what is left is
    /// what was said and its answer. Neither is taken out of the stored thread.
    func testACardThatIsOverLeavesTheScreen() async throws {
        let (_, conversation, _) = await open(transport: ScriptedCoachTransport(failures: [.broken, .broken]))
        let asked = conversation.append(.person, [CoachBlock(.text("had a mug of spiced wine"))])
        conversation.append(.coach, [CoachBlock(.consent)], answers: asked)
        XCTAssertEqual(conversation.shown.map(\.id), [asked])

        await conversation.askClaude(asked)
        XCTAssertEqual(conversation.shown.last?.blocks.map(\.kind), [.gate(.failed(.apiError, messageID: asked))])

        await conversation.askClaude(asked, trigger: .retry)
        XCTAssertEqual(conversation.shown.count, 2)
        XCTAssertNotNil(conversation.shown.last?.read)
        XCTAssertEqual(conversation.messages.count, 4)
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
        let asked = conversation.append(.person, [CoachBlock(.text("is my coffee creeping up?"))])

        await conversation.askClaude(asked)

        XCTAssertEqual(transport.requests.map(\.ability), [nil, .ask])
        let result = try XCTUnwrap(transport.requests.last?.toolResults.first)
        XCTAssertNil(result.refused)
        let reply = try XCTUnwrap(conversation.messages.first { $0.answers == asked && $0.from == .coach })
        XCTAssertEqual(reply.answeredBy, .claude(.ask))
        XCTAssertTrue(reply.blocks.contains { if case .chart = $0.kind { true } else { false } })
    }

    /// A second message goes when the first is answered, a chart shows before its words, and Stop drops only the
    /// answer under way.
    func testASecondMessageIsAnsweredAfterTheFirst() async throws {
        let transport = ScriptedCoachTransport()
        let (_, conversation, _) = await open(transport: transport)
        let first = conversation.append(.person, [CoachBlock(.text("why are my Thursdays so heavy?"))])
        let second = conversation.append(.person, [CoachBlock(.text("and my Fridays?"))])
        async let one: Void = conversation.askClaude(first)
        async let two: Void = conversation.askClaude(second)
        _ = await (one, two)
        XCTAssertEqual(conversation.messages.compactMap(\.answers), [first, second])
        XCTAssertEqual(transport.requests.compactMap(\.text), ["why are my Thursdays so heavy?", "and my Fridays?"])
    }

    func testAChartShowsWhileTheWordsAreStillComing() async throws {
        let spec = WireValue.object([
            "series": .array([.object(["habit": .number(1), "measure": .string("count")])]), "range": .string("30d"),
            "view": .string("line"),
        ])
        let chart = WireBlock(type: "chart", id: "b1", alt: "Coffee", fields: .object(["spec": spec]))
        let (_, conversation, _) = await open(transport: ScriptedCoachTransport(scripts: [.talk: { _ in [.block(chart)] }], holds: true))
        let asked = conversation.append(.person, [CoachBlock(.text("why are my Thursdays so heavy?"))])
        let turn = Task { await conversation.askClaude(asked, ability: .talk) }
        for _ in 0..<100 where conversation.working?.blocks.isEmpty != false { try await Task.sleep(for: .milliseconds(10)) }
        guard case .chart? = conversation.working?.blocks.first?.kind else { return XCTFail("\(String(describing: conversation.working))") }
        conversation.stop()
        await turn.value
        XCTAssertNil(conversation.working)
        XCTAssertFalse(conversation.messages.contains { $0.answers == asked })
    }

    /// Clear is for good: an answer under way is dropped, and what the store still holds is not read back.
    func testClearedMessagesDoNotComeBack() async throws {
        let (journal, conversation, coach) = await open(transport: ScriptedCoachTransport(holds: true))
        let asked = conversation.append(.person, [CoachBlock(.text("why are my Thursdays so heavy?"))])
        let stored = conversation.messages
        let turn = Task { await conversation.askClaude(asked, ability: .talk) }
        for _ in 0..<100 where conversation.working == nil { try await Task.sleep(for: .milliseconds(10)) }
        conversation.clear()
        await turn.value
        conversation.restore(stored)
        XCTAssertTrue(conversation.messages.isEmpty)
        XCTAssertTrue(coach.kept.isEmpty)
        let later = CoachMessage(id: "later", from: .person, at: journal.clock().addingTimeInterval(60), blocks: [CoachBlock(.text("hello"))])
        conversation.restore([later])
        XCTAssertEqual(conversation.messages.map(\.id), ["later"])
    }

    /// The server's router is skipped only where the words are plain.
    func testPlainWordsNameTheirCoach() async {
        let journal = await PreviewJournal.model()
        let context = PhoneTierContext(journal: journal, settings: SettingsModel(uid: "t", defaults: nil), navigator: Navigator())
        let cases: [(String, Ability?, TalkDomain?)] = [
            ("how many coffees this month?", .ask, nil), ("am I drinking more than last month?", .ask, nil),
            ("how much coffee should I have?", nil, nil), ("move tomorrow's session to Friday", .talk, .train),
            ("I want to start training again, 3 days a week with dumbbells", .talk, .train),
            ("plan dinners for the week", .talk, .food), ("rename wine to red wine and delete the last thing I logged", .talk, .general),
            ("did a workout this morning", nil, nil), ("had chicken for dinner", nil, nil), ("why am I so tired?", nil, nil),
        ]
        for (said, ability, domain) in cases {
            let plan = CoachRouter().plan(CoachAsk(text: said), ability: nil, context: context)
            XCTAssertEqual(plan.ability, ability, said)
            XCTAssertEqual(plan.domain, domain, said)
        }
    }
}
