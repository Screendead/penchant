import CoachPhone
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

/// The breach turn (`coach-brain.md` 5.2): no message, talk's train variant on the server, one `session.decide`.
/// It never holds the session up: past `limit` the device's own default stands and the person is told the coach
/// was not asked.
@MainActor enum BreachTurn {
    static let limit: Duration = .seconds(25)

    /// The server's `breach` trigger. Nil until `CoachPhone.Trigger` carries it, and then no breach is sent.
    static var trigger: Trigger? { Trigger(rawValue: "breach") }

    /// The live heart rate and a heart-rate breach go only under the Health tick, so a breach turn needs it whatever
    /// the kind: the server refuses a breach turn without `parts.breach`.
    static let needs: Set<CoachArea> = [.training, .health]

    static func decide(_ ask: BreachAsk, context: PhoneTierContext, coach: CoachCenter) async -> BreachDecision? {
        let journal = context.journal
        guard let trigger, await coach.gate(needs: needs) == .open, let consent = coach.consent.record else { return nil }
        var parts: [String: AttachedPart] = [
            "breach": AttachedPart(.health, ask.wire, count: "this set's reading")
        ]
        let live = TrainingParts.live(ref: ask.ref, step: ask.step, spec: ask.spec)
        parts["plan"] = TrainingParts.plan(journal, live: live) ?? AttachedPart(
            .training, .object(["live": live]), count: "this session")
        let card = coach.card(hint: nil, thread: [], context: context)
        let input = TurnInput(ability: .talk, trigger: trigger, text: nil, card: card, parts: parts)
        let tools = HandlerTools { call, areas, _ in
            await TrainingCoach().tool(call, areas: areas, context: context)
        }

        let outcome = await withTaskGroup(of: TurnOutcome?.self) { group in
            group.addTask {
                for await update in coach.client.run(input, consent: consent, tools: tools) {
                    if case .finished(let done) = update { return done }
                }
                return nil
            }
            group.addTask {
                try? await Task.sleep(for: limit)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
        guard let outcome else { return nil }
        coach.recordRead(outcome.read, at: journal.clock())
        guard outcome.reason == .ok else { return nil }
        return BreachDecision.read(outcome.reply, ask: ask)
    }
}
