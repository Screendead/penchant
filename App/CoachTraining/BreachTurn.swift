import CoachPhone
import Engine
import Foundation
import Store

/// A bound broken during a session, as the breach turn sends it (`parts.breach`, wire.js `validBreach`).
struct BreachAsk: Sendable, Equatable {
    var kind: BreachKind
    var step: Int
    var value: Double
    /// Nil when no heart rate is read.
    var bpm: Int?
    /// The session under way, a `SessionRef`'s text.
    var ref: String
    var spec: SessionSpec?
    /// The set or step that broke it and the one after, in words: the coach is not left to count to a step's number.
    var on: String?
    var next: String?

    /// "Romanian deadlift, set 2 of 2, aim 8–15 reps, 20 kg".
    static func words(_ step: PlayerStep?, kg: Double? = nil) -> String? {
        guard let step else { return nil }
        let set = step.set.map { "set \($0) of \(step.sets ?? $0)" }
        let load = kg.map { "\($0.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "en_GB")))) kg" }
        return [SessionRun.name(step.block), set, SessionWords.reps(step.block.reps).map { "aim \($0)" }, load].compactMap { $0 }.joined(separator: ", ")
    }

    var wire: WireValue {
        var o: [String: WireValue] = [
            "kind": .string(kind.rawValue), "step": .number(Double(step)),
            "value": .number((value * 100).rounded() / 100),
        ]
        o["bpm"] = bpm.map { .number(Double($0)) } ?? .null
        return .object(o)
    }
}

/// The coach's answer to a breach: the one `session.decide`, and any dose change or swap for the session under way,
/// which the session runtime applies through its own actions.
struct BreachDecision: Sendable, Equatable {
    var verdict: BreachVerdict
    var why: String
    var restSec: Int?
    var changes: [ProposedAction] = []

    /// The frozen `decide` checks (functions/coach_talk.js `readsAs` and `checkTurnAction`), so a reply the server
    /// passed is still refused here if this build reads it otherwise. Nil: acceptable.
    static func refusal(_ input: WireValue, breach: BreachKind?) -> String? {
        guard case .object(let o) = input, let raw = o["verdict"]?.string, BreachVerdict(rawValue: raw) != nil,
            let why = o["why"]?.string, !why.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            why.count <= maxWhy
        else { return "shape" }
        guard let breach else { return "no_breach" }
        let rest = o["restSec"]
        if let rest, rest != .null {
            guard case .number(let n) = rest, n == n.rounded(), (15...600).contains(n) else { return "rest_sec" }
        }
        if raw == BreachVerdict.rest.rawValue && (rest == nil || rest == .null) { return "rest_sec" }
        if breach == .hrStop && (raw == BreachVerdict.carryOn.rawValue || raw == BreachVerdict.push.rawValue) {
            return "stop_verdict"
        }
        return nil
    }

    /// Exactly one acceptable `session.decide`, else nil and the device answers alone.
    static func read(_ reply: Reply?, ask: BreachAsk) -> BreachDecision? {
        guard let reply else { return nil }
        let decides = reply.actions.filter { $0.tool == "session.decide" }
        guard decides.count == 1, let d = decides.first, refusal(d.input, breach: ask.kind) == nil,
            let verdict = d.input["verdict"]?.string.flatMap(BreachVerdict.init(rawValue:)),
            let why = d.input["why"]?.string
        else { return nil }
        let rest: Int? = if case .number(let n)? = d.input["restSec"] { Int(n) } else { nil }
        let changes = reply.actions.filter { a in
            ["session.adjustDose", "session.swapExercise"].contains(a.tool) && a.input["session"]?.string == ask.ref
        }
        return BreachDecision(
            verdict: verdict, why: why.trimmingCharacters(in: .whitespacesAndNewlines), restSec: rest, changes: changes)
    }

    /// The frozen readsAs's limit; the server asks the model for 200.
    static let maxWhy = 240
}

/// The coach during a session: whether it can be asked, and its answer to a broken bound (one `session.decide`, with any
/// change to what is ahead). It never holds the session past `limit`: the device's own default then stands.
@MainActor final class SessionCoach: SessionCoaching {
    static let limit: Duration = .seconds(25)
    /// The live heart rate goes only under the Health tick, and the server refuses a breach turn without it.
    static let needs: Set<CoachArea> = [.training, .health]

    private let context: PhoneTierContext
    private weak var coach: CoachCenter?

    init(context: PhoneTierContext, coach: CoachCenter) {
        self.context = context
        self.coach = coach
    }

    func reachable() -> AsyncStream<CoachReach> {
        AsyncStream { sink in
            let task = Task { [weak coach] in
                guard let changes = coach?.reach.changes() else { return sink.finish() }
                for await _ in changes {
                    guard let gate = await coach?.gate(needs: [.training]) else { break }
                    sink.yield(gate != .open ? .closed : coach?.consent.ticked(.health) == true ? .open : .withoutHeart)
                }
                sink.finish()
            }
            sink.onTermination = { _ in task.cancel() }
        }
    }

    func answer(_ ask: BreachAsk) async -> (decision: BreachDecision, plan: SessionPlan?)? {
        guard let decision = await decide(ask) else { return nil }
        guard !decision.changes.isEmpty else { return (decision, nil) }
        let journal = context.journal
        var landed = false
        for change in decision.changes {
            let blocks = await TalkReply.run(change, journal: journal, confirmed: true)
            if blocks.contains(where: { if case .receipt(_, _, false) = $0.kind { true } else { false } }) { landed = true }
        }
        let plan = landed ? journal.scheduled(count: 14).first { $0.ref == ask.ref }?.plan : nil
        return (decision, plan)
    }

    private func decide(_ ask: BreachAsk) async -> BreachDecision? {
        let journal = context.journal
        guard let coach, await coach.gate(needs: Self.needs) == .open, let consent = coach.consent.record else { return nil }
        let live = TrainingParts.live(ref: ask.ref, step: ask.step, spec: ask.spec, on: ask.on, next: ask.next)
        let parts: [String: AttachedPart] = [
            "breach": AttachedPart(.health, ask.wire, count: "this set's reading"),
            "plan": TrainingParts.plan(journal, live: live)
                ?? AttachedPart(.training, .object(["live": live]), count: "this session"),
        ]
        let card = coach.card(hint: nil, thread: [], context: context)
        let input = TurnInput(ability: .talk, trigger: .breach, text: nil, card: card, parts: parts)
        let client = coach.client
        let outcome = await withTaskGroup(of: TurnOutcome?.self) { group in
            group.addTask {
                for await update in client.run(input, consent: consent) { if case .finished(let done) = update { return done } }
                return nil
            }
            group.addTask {
                try? await Task.sleep(for: Self.limit)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
        guard let outcome else { return nil }
        coach.recordRead(outcome.read, at: journal.clock())
        return outcome.reason == .ok ? BreachDecision.read(outcome.reply, ask: ask) : nil
    }
}
