import CoachPhone
import Engine
import Foundation
import Observation
import Store

// The long abilities (`coach-brain.md` 5 and 12): one `coachLong` turn through the coach's one client, with its
// status lines, elapsed time and Stop. Only status streams; the reply arrives whole, after the server's checks, or
// not at all.

@MainActor @Observable final class LongTurn {
    let ability: Ability
    private(set) var stages: [Stage] = []
    private(set) var startedAt: Date?
    var running: Bool { task != nil }

    @ObservationIgnored private var task: Task<TurnOutcome?, Never>?

    init(_ ability: Ability) { self.ability = ability }

    /// Nil when stopped. `parts` holds the ability's one part, already checked against the consent.
    func run(
        coach: CoachCenter, context: PhoneTierContext, trigger: Trigger = .message, text: String? = nil,
        parts: [String: AttachedPart] = [:], tools: any PhoneTools = NoPhoneTools(), turnId: String = UUID().uuidString
    ) async -> TurnOutcome? {
        guard task == nil, let consent = coach.consent.record else { return nil }
        stages = []
        startedAt = context.journal.clock()
        let input = TurnInput(
            callable: .coachLong, ability: ability, trigger: trigger, text: text,
            card: coach.card(hint: nil, thread: [], context: context), parts: parts, turnId: turnId)
        let stream = coach.client.run(input, consent: consent, tools: tools)
        let running = Task { [weak self] () -> TurnOutcome? in
            for await update in stream {
                switch update {
                case .status(let stage, _): self?.stages.append(stage)
                case .text, .block: break
                case .finished(let outcome): return outcome
                }
            }
            return nil
        }
        task = running
        let outcome = await running.value
        task = nil
        guard let outcome, outcome.reason != .stopped else { return nil }
        coach.allowance.band = outcome.band
        if outcome.reason == .ok { coach.recordRead(outcome.read, at: context.journal.clock()) }
        return outcome
    }

    /// Cancels the call and drops any reply: nothing is saved, and a turn that never ended is not charged.
    func stop() { task?.cancel() }

    /// The lines the working page shows, one per stage reached.
    var lines: [String] {
        guard !stages.isEmpty else { return [ability == .look ? "Counting" : "Writing"] }
        var seen: [Stage] = []
        for stage in stages where seen.last != stage { seen.append(stage) }
        return seen.map(WorkingWords.line)
    }
}

/// What the gates say before a long turn is sent, in the confirm's own words.
enum LongGate {
    static func words(_ gate: Gate) -> String? {
        switch gate {
        case .open: nil
        case .verify: "Claude needs a verified account."
        case .consent: "Your coach can't read your journal yet."
        case .area(let missing): "That needs \(areaWords(missing)), which you haven't allowed."
        case .offline: "No connection. Nothing has been sent."
        case .spent: "That's today's Claude time."
        }
    }

    static func areaWords(_ areas: Set<CoachArea>) -> String {
        let names = CoachArea.allCases.filter(areas.contains).map { area -> String in
            switch area {
            case .habits: "habits"
            case .food: "food"
            case .training: "training"
            case .mood: "mood"
            case .notes: "notes"
            case .health: "Health"
            case .calendar: "calendar"
            case .findings: "findings"
            }
        }
        return ListFormatter.localizedString(byJoining: names)
    }
}

extension JSONValue {
    /// The same value on the coach's wire.
    var wire: WireValue {
        switch self {
        case .null: .null
        case .bool(let b): .bool(b)
        case .int(let i): .number(Double(i))
        case .double(let d): .number(d)
        case .string(let s): .string(s)
        case .array(let a): .array(a.map(\.wire))
        case .object(let o): .object(Dictionary(o.entries.map { ($0.key, $0.value.wire) }, uniquingKeysWith: { a, _ in a }))
        }
    }
}
