import Foundation
import Testing

@testable import CoachPhone

private let now = Date(timeIntervalSince1970: 1_800_000_000)

private func card(recent: [CardTurn] = []) -> ContextCard {
    ContextCard(
        now: now, timeZone: "Europe/London", locale: "en_GB", units: "kilograms", areas: [],
        habits: [CardHabit(n: 1, name: "Coffee", unit: "cup", archived: false)], recent: recent)
}

private func outcome(_ stream: AsyncStream<TurnUpdate>) async -> TurnOutcome? {
    var last: TurnOutcome?
    for await update in stream { if case .finished(let o) = update { last = o } }
    return last
}

private struct Rows: PhoneTools {
    var areas: [CoachArea]
    func run(_ call: ToolCall, areas: Set<CoachArea>, ability: Ability?) async -> ToolResult {
        ToolResult(id: call.id, tool: call.tool, output: .array([.number(9)]), areas: self.areas)
    }
}

@Test func gatesFailInThePlansOrder() {
    let all = ConsentRecord(areas: Set(CoachArea.allCases), at: now)
    let some = ConsentRecord(areas: [.habits], at: now)
    let spent = AllowanceBand(.spent, returnsAt: Date().addingTimeInterval(3600))
    #expect(Gate.check(verified: false, consent: nil, needs: [.notes], online: false, band: spent) == .verify)
    #expect(Gate.check(verified: true, consent: nil, needs: [.notes], online: false, band: spent) == .consent)
    #expect(Gate.check(verified: true, consent: some, needs: [.notes], online: false, band: spent) == .area([.notes]))
    #expect(Gate.check(verified: true, consent: all, needs: [.notes], online: false, band: spent) == .offline)
    #expect(Gate.check(verified: true, consent: all, needs: [.notes], online: true, band: spent) == .spent(returns: spent.returns))
    #expect(Gate.check(verified: true, consent: all, needs: [.notes], online: true, band: .plenty) == .open)
    let returned = AllowanceBand(.spent, returnsAt: Date().addingTimeInterval(-60))
    #expect(Gate.check(verified: true, consent: all, needs: [], online: true, band: returned) == .open)
}

@Test func anUntickedAreaNeverLeaves() async {
    let transport = ScriptedCoachTransport()
    let client = CoachClient(transport: transport)
    let consent = ConsentRecord(areas: [.mood], at: now)
    let input = TurnInput(
        ability: .talk, text: "why are Thursdays heavy?",
        card: card(recent: [
            CardTurn(who: .coach, text: "About notes", areas: [.notes]), CardTurn(who: .coach, text: "About mood", areas: [.mood]),
        ]),
        parts: [
            "notes": AttachedPart(.notes, .array([.string("long day")]), count: "3 notes"),
            "mood": AttachedPart(.mood, .array([.number(4)]), count: "14 days of mood"),
        ])
    let result = await outcome(client.run(input, consent: consent))
    let sent = transport.requests[0]
    #expect(Array(sent.parts.keys) == ["mood"])
    #expect(sent.card.habits == nil)
    #expect(sent.card.recent.map(\.text) == ["About mood"])
    #expect(sent.card.areas == [.mood])
    #expect(sent.caps.contains("coach1"))
    #expect(result?.read.words == "Claude · read: mood")
    #expect(result?.read.counts == [ReadCount(.mood, "14 days of mood")])
    #expect(result?.reply?.text == "Yes, a bit.")
}

@Test func aRowQuotingAnUntickedAreaNeverLeaves() async {
    let transport = ScriptedCoachTransport()
    let client = CoachClient(transport: transport)
    let rows = AttachedPart.RowGate(areas: [[], [.notes], [.mood]], one: "description", many: "descriptions")
    let value = WireValue.array([.string("busiest on Fridays"), .string("tagged work"), .string("felt tense")])
    let input = TurnInput(
        ability: .talk, text: "why Fridays?", card: card(),
        parts: [
            "descriptions": AttachedPart(.habits, value, count: "3 descriptions", rows: rows),
            "letters": AttachedPart(.habits, .array([.string("only tags")]), count: "1 letter", rows: .init(areas: [[.notes]], one: "letter", many: "letters")),
        ])
    let result = await outcome(client.run(input, consent: ConsentRecord(areas: [.habits, .mood], at: now)))
    let sent = transport.requests[0]
    #expect(sent.caps.contains("patterns1"))
    #expect(Array(sent.parts.keys) == ["descriptions"])
    #expect(sent.parts["descriptions"] == .array([.string("busiest on Fridays"), .string("felt tense")]))
    #expect(result?.read.counts == [ReadCount(.habits, "2 descriptions")])
}

@Test func aQuestionAloneReadsAsTheQuestionAndHabitNames() async {
    let client = CoachClient(transport: ScriptedCoachTransport())
    let consent = ConsentRecord(areas: [.habits], at: now)
    let result = await outcome(client.run(TurnInput(ability: .talk, text: "hello", card: card()), consent: consent))
    #expect(result?.read.words == "Claude · read: your question, habit names")
}

@Test func aToolRoundCallsAgainWithTheCarryAndCountsWhatItSent() async {
    let transport = ScriptedCoachTransport()
    let client = CoachClient(transport: transport)
    let consent = ConsentRecord(areas: [.habits], at: now)
    let input = TurnInput(ability: .ask, text: "how many coffees this week?", card: card())
    let result = await outcome(client.run(input, consent: consent, tools: Rows(areas: [.habits])))
    #expect(transport.requests.map(\.round) == [0, 1])
    #expect(transport.requests[1].carry == "c1")
    #expect(transport.requests[1].turnId == transport.requests[0].turnId)
    #expect(transport.requests[1].toolResults.first?.output == .array([.number(9)]))
    #expect(result?.read.areas == [.habits])
    #expect(result?.reply?.blocks.first?.type == "table")
}

/// Records the ability each tool call ran under.
private final class Seen: PhoneTools, @unchecked Sendable {
    private let lock = NSLock()
    private var list: [Ability?] = []
    var abilities: [Ability?] { lock.withLock { list } }
    func run(_ call: ToolCall, areas: Set<CoachArea>, ability: Ability?) async -> ToolResult {
        lock.withLock { list.append(ability) }
        return ToolResult(id: call.id, tool: call.tool, output: .array([.number(9)]), areas: [.habits])
    }
}

@Test func anUnroutedTurnKeepsTheAbilityTheRouterChose() async {
    let sample = ScriptedCoachTransport.sample
    // An unrouted request plays `talk`'s script; here it stands in for the router choosing ask.
    let transport = ScriptedCoachTransport(scripts: [.talk: { sample[.ask]!($0) }, .ask: sample[.ask]!])
    let client = CoachClient(transport: transport)
    let tools = Seen()
    let input = TurnInput(text: "how many coffees this week?", card: card())
    let result = await outcome(client.run(input, consent: ConsentRecord(areas: [.habits], at: now), tools: tools))
    #expect(transport.requests.map(\.ability) == [nil, .ask])
    #expect(tools.abilities == [.ask])
    #expect(result?.ability == .ask)
}

private final class Token: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    var renewals: Int { lock.withLock { count } }
    func renew() -> Bool {
        lock.withLock { count += 1 }
        return true
    }
}

/// The token says what the account was when it was issued, so an email verified since is refused once.
@Test(arguments: [true, false]) func aRefusedTurnIsAskedAgainOnceWithANewToken(verified: Bool) async {
    let token = Token()
    let talk = ScriptedCoachTransport.sample[.talk]!
    let transport = ScriptedCoachTransport(scripts: [
        .talk: { verified && token.renewals > 0 ? talk($0) : [.done(TurnDone(reason: .unverified))] }
    ])
    let client = CoachClient(transport: transport) { token.renew() }
    let input = TurnInput(ability: .talk, text: "why are Thursdays heavy?", card: card())
    let result = await outcome(client.run(input, consent: ConsentRecord(areas: [.habits], at: now)))
    #expect(transport.requests.count == 2)
    #expect(token.renewals == 1)
    #expect(result?.reason == (verified ? .ok : .unverified))
}

/// "My coffee is 95 mg a cup" goes to the logging step, which has nothing to log and passes it on.
@Test func aTurnFollowsTheAbilityThatTakesItOver() async {
    let sample = ScriptedCoachTransport.sample
    let transport = ScriptedCoachTransport(scripts: [.log: { sample[.ask]!($0) }, .ask: sample[.ask]!])
    let tools = Seen()
    let input = TurnInput(ability: .log, text: "my coffee is 95 mg a cup", card: card())
    let result = await outcome(
        CoachClient(transport: transport).run(input, consent: ConsentRecord(areas: [.habits], at: now), tools: tools))
    #expect(transport.requests.map(\.ability) == [.log, .ask])
    #expect(tools.abilities == [.ask])
    #expect(result?.ability == .ask)
}

@Test func aToolResultOutsideTheConsentIsRefused() async {
    let transport = ScriptedCoachTransport()
    let client = CoachClient(transport: transport)
    let consent = ConsentRecord(areas: [.habits], at: now)
    let input = TurnInput(ability: .ask, text: "what do my notes say?", card: card())
    let result = await outcome(client.run(input, consent: consent, tools: Rows(areas: [.notes])))
    #expect(transport.requests[1].toolResults.first?.refused == "area")
    #expect(transport.requests[1].toolResults.first?.output == .null)
    #expect(result?.read.areas == [])
}

@Test func aRetryKeepsTheTurnId() async {
    let transport = ScriptedCoachTransport(failures: [.unavailable])
    let client = CoachClient(transport: transport)
    let consent = ConsentRecord(areas: [], at: now)
    let result = await outcome(client.run(TurnInput(ability: .talk, text: "hello", card: card()), consent: consent))
    #expect(transport.requests.count == 2)
    #expect(transport.requests[0].turnId == transport.requests[1].turnId)
    #expect(result?.reason == .ok)
}

@Test func failuresMapToTheirOwnReasons() async {
    let consent = ConsentRecord(areas: [], at: now)
    for (failure, reason) in [(TransportError.offline, Reason.offline), (.deadline, .timeout), (.resourceExhausted, .enough)] {
        let client = CoachClient(transport: ScriptedCoachTransport(failures: [failure]))
        let result = await outcome(client.run(TurnInput(ability: .talk, text: "hello", card: card()), consent: consent))
        #expect(result?.reason == reason)
        #expect(result?.reply == nil)
    }
    for failure in [TransportError.unavailable, .broken] {
        let twice = CoachClient(transport: ScriptedCoachTransport(failures: [failure, failure]))
        let result = await outcome(twice.run(TurnInput(ability: .talk, text: "hello", card: card()), consent: consent))
        #expect(result?.reason == .apiError)
    }
}

@Test func theServersBandIsKeptAndGatesTheNextTurn() async {
    let spent = AllowanceBand(.spent, returnsAt: Date().addingTimeInterval(3600))
    let transport = ScriptedCoachTransport(scripts: [.talk: { _ in [.done(TurnDone(reason: .enough, left: spent))] }])
    let client = CoachClient(transport: transport)
    let consent = ConsentRecord(areas: [], at: now)
    let result = await outcome(client.run(TurnInput(ability: .talk, text: "hello", card: card()), consent: consent))
    #expect(result?.reason == .enough)
    #expect(await client.gate(verified: true, consent: consent, needs: [], online: true) == .spent(returns: spent.returns))
}

@Test func theBandsShareIsReadAndOptional() throws {
    let fine = #"{"level":"plenty","returnsAt":null,"share":"twoThirds"}"#
    #expect(try JSONDecoder().decode(AllowanceBand.self, from: Data(fine.utf8)).share == "twoThirds")
    let old = #"{"level":"low"}"#
    #expect(try JSONDecoder().decode(AllowanceBand.self, from: Data(old.utf8)) == AllowanceBand(.low))
}

@Test func aBlockIsFlatOnTheWire() throws {
    let json = #"{"type":"chart","id":"b1","alt":"Wine, two months.","spec":{"view":"line"}}"#
    let block = try JSONDecoder().decode(WireBlock.self, from: Data(json.utf8))
    #expect(block.type == "chart")
    #expect(block.fields["spec"]?["view"]?.string == "line")
    let again = try JSONDecoder().decode(WireBlock.self, from: JSONEncoder().encode(block))
    #expect(again == block)
}

@Test func anEventRoundTripsThroughItsWireShape() throws {
    let events: [TurnEvent] = [
        .status(.counting, detail: nil), .text("Yes"), .need(tools: [ToolCall(id: "1", tool: "look_up", input: .null)], carry: "c"),
        .need(tools: [ToolCall(id: "2", tool: "run_queries", input: .null)], carry: "d", ability: .ask),
        .done(TurnDone(reply: Reply(text: "Yes, a bit."), ability: .talk, left: AllowanceBand(.low))),
    ]
    for event in events {
        let data = try JSONEncoder().encode(WireEvent(event))
        #expect(try JSONDecoder().decode(WireEvent.self, from: data).event == event)
    }
}

@Test func aLongDoneEventKeepsItsCheckedFieldsAndWithheld() throws {
    let ok = """
        {"type":"done","done":{"reason":"ok","ability":"letter","clarify":null,"left":{"level":"plenty"},"variant":null,
        "reply":{"v":1,"text":"A\\nb\\n\\nC\\nd","blocks":[],"actions":[],
        "letter":{"sections":[{"heading":"A","body":"b"}],"toTest":[],"quotes":[],"withheld":1,
        "left":[{"kind":"toTest","reason":"quote"}]}}}}
        """
    let reply = try #require(JSONDecoder().decode(WireEvent.self, from: Data(ok.utf8)).done?.reply)
    #expect(reply.letter?["left"]?.array?.first?["kind"]?.string == "toTest")
    let failed = """
        {"type":"done","done":{"reason":"other","reply":null,"ability":"letter","clarify":null,"left":{"level":"plenty"},
        "variant":null,"withheld":[{"kind":"section","reason":"digits"}]}}
        """
    let done = try #require(JSONDecoder().decode(WireEvent.self, from: Data(failed.utf8)).done)
    #expect(done.reason == .other && done.withheld?.array?.count == 1)
}
