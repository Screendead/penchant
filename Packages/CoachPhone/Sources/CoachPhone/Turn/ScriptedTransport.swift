import Foundation

/// A transport that plays a script: previews, renders and tests never reach a server or Claude.
public final class ScriptedCoachTransport: CoachTransport, @unchecked Sendable {
    public typealias Script = @Sendable (TurnRequest) -> [TurnEvent]

    private let lock = NSLock()
    private var scripts: [Ability: Script]
    private var fallback: Script
    private var sent: [TurnRequest] = []
    /// Failures thrown, one per call, before any script plays.
    private var failures: [TransportError]
    /// True: the stream never ends after its events, so a working row can be drawn.
    private let holds: Bool

    public init(
        scripts: [Ability: Script] = ScriptedCoachTransport.sample, failures: [TransportError] = [], holds: Bool = false,
        fallback: @escaping Script = { _ in [.done(TurnDone(reason: .notAboutJournalOrApp))] }
    ) {
        self.scripts = scripts
        self.failures = failures
        self.holds = holds
        self.fallback = fallback
    }

    /// Every request received, in order.
    public var requests: [TurnRequest] { lock.withLock { sent } }

    public func turn(_ callable: CoachCallable, _ request: TurnRequest) -> AsyncThrowingStream<TurnEvent, Error> {
        let (failure, events): (TransportError?, [TurnEvent]) = lock.withLock {
            sent.append(request)
            if !failures.isEmpty { return (failures.removeFirst(), []) }
            let script = request.ability.flatMap { scripts[$0] } ?? scripts[.talk] ?? fallback
            return (nil, script(request))
        }
        let holds = holds
        return AsyncThrowingStream { continuation in
            if let failure { return continuation.finish(throwing: failure) }
            for event in events { continuation.yield(event) }
            if !holds { continuation.finish() }
        }
    }

    public func eraseAllowance() async throws {}

    /// One canned reply per M3 ability, with made-up words only, in the shapes `functions/coach_turn/turn.js` sends:
    /// status lines carry no detail, `log` proposes `entry.log` actions in the entry reader's shape, `notes` sends a
    /// `question` block only for a note trigger whose caps list `block.question`, `ask` names its queries by id.
    public static let sample: [Ability: Script] = [
        .talk: { _ in
            [
                .status(.routing, detail: nil), .status(.writing, detail: nil), .text("Yes, a bit."),
                .done(TurnDone(reply: Reply(text: "Yes, a bit."), ability: .talk)),
            ]
        },
        .log: { request in
            let at = Date(timeIntervalSince1970: Double(request.card.now) / 1000 - 30 * 60)
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: at)
            let date = String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
            let time = String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
            return [
                .status(.routing, detail: nil), .status(.writing, detail: nil),
                .done(
                    TurnDone(
                        reply: Reply(
                            text: "Is this right?",
                            actions: [
                                ProposedAction(
                                    tool: "entry.log",
                                    input: .object([
                                        "habit": .number(1), "amount": .number(2), "date": .string(date), "time": .string(time),
                                        "note": .string(""), "tags": .array([]),
                                    ]))
                            ]), ability: .log)),
            ]
        },
        .ask: { request in
            if request.round == 0 {
                return [
                    .status(.routing, detail: nil), .status(.counting, detail: nil),
                    .need(
                        tools: [
                            ToolCall(
                                id: "t1", tool: "run_queries",
                                input: .object([
                                    "queries": .array([
                                        .object([
                                            "id": .string("q1"),
                                            "sql": .string("select count(*) as n from entries where week = '2026-12-14'"),
                                        ])
                                    ])
                                ]))
                        ], carry: "c1", ability: .ask),
                ]
            }
            return [
                .status(.counting, detail: nil),
                .done(
                    TurnDone(
                        reply: Reply(
                            text: "9 this week.",
                            blocks: [
                                WireBlock(type: "table", id: "b1", alt: "9 coffees this week.", fields: .object(["query": .string("q1")]))
                            ]),
                        ability: .ask)),
            ]
        },
        .notes: { request in
            let asks = request.trigger == .note && request.caps.contains("block.question")
            let question = WireBlock(
                type: "question", id: "b1", alt: "Was that at home?",
                fields: .object(["question": .string("Was that at home?"), "quote": .string("long day")]))
            return [
                .status(.writing, detail: nil),
                .done(
                    TurnDone(
                        reply: Reply(
                            text: "Tags suggested.",
                            blocks: asks ? [question] : [],
                            actions: [
                                ProposedAction(
                                    tool: "tags.apply",
                                    input: .object([
                                        "tags": .array([.object(["path": .string("feeling/stressed"), "quote": .string("long day")])])
                                    ]))
                            ]), ability: .notes)),
            ]
        },
        .tags: { _ in
            [
                .status(.writing, detail: nil),
                .done(
                    TurnDone(
                        reply: Reply(
                            text: "2 to tidy.",
                            actions: [
                                ProposedAction(
                                    tool: "tags.merge",
                                    input: .object(["from": .array([.string("stressed")]), "to": .string("feeling/stressed")])),
                                ProposedAction(
                                    tool: "tags.merge",
                                    input: .object(["from": .array([.string("work stuff")]), "to": .string("work")])),
                            ]), ability: .tags))
            ]
        },
        .names: { _ in
            [
                .status(.writing, detail: nil),
                .done(
                    TurnDone(
                        reply: Reply(
                            text: "Other names added.",
                            actions: [
                                ProposedAction(
                                    tool: "habit.names",
                                    input: .object(["names": .array([.string("cigs"), .string("smokes")])]))
                            ]), ability: .names))
            ]
        },
    ]
}
