import Foundation

public enum TransportError: Error, Equatable, Sendable {
    case offline
    /// The token may be stale: refreshed once, then retried.
    case permissionDenied
    case unavailable, deadline
    /// The server threw: its fault, never Claude's.
    case broken
    case resourceExhausted
    case other(String)
}

/// The network under the client. `LiveCoachCalls` in the app speaks Firebase; `ScriptedCoachTransport` speaks
/// from a script. Nothing else in the app calls a callable.
public protocol CoachTransport: Sendable {
    func turn(_ callable: CoachCallable, _ request: TurnRequest) -> AsyncThrowingStream<TurnEvent, Error>
}

/// A part ready to attach: its area, the data, and its line for the "what I read" list.
public struct AttachedPart: Sendable, Equatable {
    public var area: CoachArea
    public var value: WireValue
    public var count: String
    public var rows: RowGate?

    public init(_ area: CoachArea, _ value: WireValue, count: String, rows: RowGate? = nil) {
        self.area = area
        self.value = value
        self.count = count
        self.rows = rows
    }

    /// For a part whose value is an array: the areas each row quotes beyond the part's own, in order, and the words
    /// that count the rows left.
    public struct RowGate: Sendable, Equatable {
        public var areas: [Set<CoachArea>]
        public var one: String
        public var many: String

        public init(areas: [Set<CoachArea>], one: String, many: String) {
            self.areas = areas
            self.one = one
            self.many = many
        }
    }

    /// The part as it may leave under `ticked`: nil when its area is unticked, or when every row quotes an
    /// unticked one.
    public func sendable(under ticked: Set<CoachArea>) -> AttachedPart? {
        guard ticked.contains(area) else { return nil }
        guard let rows, let all = value.array, rows.areas.count == all.count else { return rows == nil ? self : nil }
        let kept = zip(all, rows.areas).filter { $0.1.isSubset(of: ticked) }.map(\.0)
        guard !kept.isEmpty else { return nil }
        return AttachedPart(area, .array(kept), count: "\(kept.count) \(kept.count == 1 ? rows.one : rows.many)")
    }
}

/// Runs the tools a specialist asks the phone for. `areas` is the consent now; a tool reads nothing outside it.
public protocol PhoneTools: Sendable {
    /// `ability`: the one that answers, which may be another than the phone named.
    func run(_ call: ToolCall, areas: Set<CoachArea>, ability: Ability?) async -> ToolResult
}

public struct NoPhoneTools: PhoneTools {
    public init() {}
    public func run(_ call: ToolCall, areas: Set<CoachArea>, ability: Ability?) async -> ToolResult {
        ToolResult(id: call.id, tool: call.tool, refused: "unknown_tool")
    }
}

public struct TurnInput: Sendable {
    public var callable: CoachCallable
    public var ability: Ability?
    public var trigger: Trigger
    public var text: String?
    public var card: ContextCard
    public var parts: [String: AttachedPart]
    /// Set to send a turn again without a second charge.
    public var turnId: String
    public var domain: TalkDomain?

    public init(
        callable: CoachCallable = .coachTurn, ability: Ability? = nil, trigger: Trigger = .message, text: String?,
        card: ContextCard, parts: [String: AttachedPart] = [:], turnId: String = UUID().uuidString,
        domain: TalkDomain? = nil
    ) {
        self.callable = callable
        self.ability = ability
        self.trigger = trigger
        self.text = text
        self.card = card
        self.parts = parts
        self.turnId = turnId
        self.domain = domain
    }
}

public struct TurnOutcome: Sendable, Equatable {
    public var reason: Reason
    public var reply: Reply?
    public var ability: Ability?
    public var clarify: Clarify?
    public var read: ReadLine
    public var band: AllowanceBand
    /// A failed letter's withheld passages (`TurnDone.withheld`), whatever the reason.
    public var withheld: WireValue? = nil
}

public enum TurnUpdate: Sendable, Equatable {
    case status(Stage, detail: String?)
    /// Prose so far, whole; dropped if the turn then fails.
    case text(String)
    /// A finished block, ahead of the rest of the reply.
    case block(WireBlock)
    case finished(TurnOutcome)
}

/// The one caller of the coach's callables: caps, tool rounds, retries, the allowance band and the "what I read"
/// line. Cancelling the task that reads `run`'s stream is Stop: the call ends and no reply comes.
public actor CoachClient {
    private let transport: any CoachTransport
    private let refreshToken: @Sendable () async -> Bool
    /// The band the server last returned.
    public private(set) var band: AllowanceBand = .plenty

    public init(transport: any CoachTransport, refreshToken: @escaping @Sendable () async -> Bool = { false }) {
        self.transport = transport
        self.refreshToken = refreshToken
    }

    public func gate(verified: Bool, consent: ConsentRecord?, needs: Set<CoachArea>, online: Bool) -> Gate {
        Gate.check(verified: verified, consent: consent, needs: needs, online: online, band: band)
    }

    public nonisolated func run(_ input: TurnInput, consent: ConsentRecord, tools: any PhoneTools = NoPhoneTools())
        -> AsyncStream<TurnUpdate>
    {
        AsyncStream { continuation in
            let task = Task { await self.drive(input, consent: consent, tools: tools, into: continuation) }
            continuation.onTermination = { _ in task.cancel() }
        }
    }


    private func drive(
        _ input: TurnInput, consent: ConsentRecord, tools: any PhoneTools,
        into continuation: AsyncStream<TurnUpdate>.Continuation
    ) async {
        // A part or stored turn whose area is not ticked never leaves, whoever attached it.
        let parts = input.parts.compactMapValues { $0.sendable(under: consent.areas) }
        var card = input.card
        card.areas = CoachArea.allCases.filter(consent.areas.contains)
        card.recent = card.recent.filter { Set($0.areas).isSubset(of: consent.areas) }
        if !consent.areas.contains(.habits) { card.habits = nil }

        var readAreas = Set(parts.values.map(\.area)).union(card.recent.flatMap(\.areas))
        var counts = parts.sorted { $0.key < $1.key }.map { ReadCount($0.value.area, $0.value.count) }
        var request = TurnRequest(
            v: CoachCaps.version, caps: CoachCaps.all, turnId: input.turnId, round: 0, ability: input.ability,
            trigger: input.trigger, text: input.text.map { String($0.prefix(2000)) }, card: card,
            parts: parts.mapValues(\.value), carry: nil, toolResults: [], domain: input.domain)
        var ability = input.ability
        var prose = ""
        var retried = false

        func finish(_ reason: Reason, _ done: TurnDone? = nil) {
            if let left = done?.left { band = left }
            let read = ReadLine(areas: readAreas, habitNames: card.habits != nil, counts: counts)
            continuation.yield(
                .finished(
                    TurnOutcome(
                        reason: reason, reply: reason == .ok ? done?.reply : nil, ability: done?.ability ?? ability,
                        clarify: done?.clarify, read: read, band: band, withheld: done?.withheld)))
            continuation.finish()
        }

        while true {
            var next: (tools: [ToolCall], carry: String, ability: Ability?)?
            do {
                for try await event in transport.turn(input.callable, request) {
                    switch event {
                    case .status(let stage, let detail): continuation.yield(.status(stage, detail: detail))
                    case .text(let delta):
                        prose += delta
                        continuation.yield(.text(prose))
                    case .block(let block): continuation.yield(.block(block))
                    case .need(let calls, let carry, let routed): next = (calls, carry, routed)
                    case .done(let done):
                        // The server reads this in the sign-in token, which says what the account was when it was issued.
                        if done.reason == .unverified, !retried { throw TransportError.permissionDenied }
                        if done.reason == .enough, done.left.level != .spent { band = AllowanceBand(.spent) }
                        return finish(done.reason, done)
                    }
                }
            } catch is CancellationError {
                return finish(.stopped)
            } catch let error as TransportError {
                if Task.isCancelled { return finish(.stopped) }
                switch error {
                case .permissionDenied where !retried:
                    retried = true
                    if await refreshToken() { continue }
                    return finish(.unverified)
                case .unavailable where !retried, .broken where !retried:
                    retried = true
                    continue
                case .offline: return finish(.offline)
                case .deadline: return finish(.timeout)
                case .unavailable, .broken: return finish(.apiError)
                case .resourceExhausted: return finish(.enough)
                case .permissionDenied: return finish(.unverified)
                case .other: return finish(.other)
                }
            } catch {
                return finish(Task.isCancelled ? .stopped : .other)
            }
            if Task.isCancelled { return finish(.stopped) }
            guard let need = next else { return finish(.other) }
            // The ability that answers holds for the rest of the turn, whichever the phone named: later rounds name it, so the
            // server skips routing.
            if let answering = need.ability, answering != .none { ability = answering }
            let limit = (ability ?? .talk).rounds
            guard request.round < limit else { return finish(.other) }

            var results: [ToolResult] = []
            for call in need.tools {
                var result = await tools.run(call, areas: consent.areas, ability: ability)
                if !Set(result.areas).isSubset(of: consent.areas) {
                    result = ToolResult(id: call.id, tool: call.tool, refused: "area")
                }
                readAreas.formUnion(result.areas)
                if let seen = result.output["photos"]?.array?.count, seen > 0, let area = result.areas.first {
                    counts.append(ReadCount(area, seen == 1 ? "1 earlier photo" : "\(seen) earlier photos"))
                }
                results.append(result)
            }
            if Task.isCancelled { return finish(.stopped) }
            request.round += 1
            request.ability = ability
            request.parts = request.parts.filter { CoachCaps.photoParts.contains($0.key) }
            request.carry = need.carry
            request.toolResults = results
            retried = false
        }
    }
}
