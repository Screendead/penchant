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

    /// One canned reply per M3 ability, with made-up words only.
    public static let sample: [Ability: Script] = [
        .talk: { _ in
            [
                .status(.routing, detail: nil), .status(.writing, detail: nil),
                .done(TurnDone(reply: Reply(text: "Yes, a bit."), ability: .talk)),
            ]
        },
        .log: { _ in
            [
                .status(.reading, detail: nil),
                .done(
                    TurnDone(
                        reply: Reply(
                            text: "",
                            actions: [
                                ProposedAction(
                                    tool: "entry.log", input: .object(["habit": .number(1), "quantity": .number(2)]))
                            ]), ability: .log)),
            ]
        },
        .ask: { request in
            if request.round == 0 {
                return [
                    .status(.counting, detail: nil),
                    .need(
                        tools: [
                            ToolCall(
                                id: "q1", tool: "run_queries",
                                input: .object(["queries": .array([.string("select count(*) from entries")])]))
                        ], carry: "c1"),
                ]
            }
            return [
                .status(.writing, detail: nil),
                .done(
                    TurnDone(
                        reply: Reply(
                            text: "9 this week.",
                            blocks: [WireBlock(type: "table", id: "b1", alt: "9 coffees this week.", fields: .object(["query": .string("q1")]))]),
                        ability: .ask)),
            ]
        },
        .notes: { _ in
            [
                .done(
                    TurnDone(
                        reply: Reply(
                            text: "",
                            blocks: [
                                WireBlock(
                                    type: "question", id: "b1", alt: "Was that at home?",
                                    fields: .object(["question": .string("Was that at home?"), "quote": .string("long day")]))
                            ],
                            actions: [
                                ProposedAction(
                                    tool: "note.tag",
                                    input: .object(["tags": .array([.string("stress")]), "quote": .string("long day")]))
                            ]), ability: .notes))
            ]
        },
        .tags: { _ in
            [
                .done(
                    TurnDone(
                        reply: Reply(
                            text: "",
                            actions: [
                                ProposedAction(
                                    tool: "tags.merge", input: .object(["from": .string("stressed"), "into": .string("stress")]))
                            ]), ability: .tags))
            ]
        },
        .names: { _ in
            [
                .done(
                    TurnDone(
                        reply: Reply(
                            text: "",
                            actions: [
                                ProposedAction(
                                    tool: "habit.names",
                                    input: .object(["names": .array([.string("cigs"), .string("smokes")])]))
                            ]), ability: .names))
            ]
        },
    ]
}
