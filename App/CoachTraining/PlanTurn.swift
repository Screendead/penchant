import CoachPhone
import Foundation
import Store

/// The coach running the plan (`training.md` section 9): a turn with no message that writes this week or next,
/// sent while "Let your coach run your plan" is on. `weekStart` when a week it serves is not written; `intakeDone`
/// once the setup questions are finished. Each week it writes applies at once, with Undo until midnight.
@MainActor enum PlanTurn {
    enum Why: String { case weekStart, intakeDone }

    /// The server's trigger. Nil until `CoachPhone.Trigger` carries it, and then no turn is sent.
    static func trigger(_ why: Why) -> Trigger? { Trigger(rawValue: why.rawValue) }

    /// The Monday of this week when the coach runs the plan and has not written it; the table serves it meanwhile.
    static func due(_ journal: JournalModel) -> DayKey? {
        let state = journal.coachState
        guard state.runsPlan, journal.trainingProfile != nil else { return nil }
        let today = journal.today
        let monday = today.adding(days: 1 - journal.days.weekday(today))
        return state.weeks.contains { $0.weekStart == monday.text } ? nil : monday
    }

    /// The outcomes of the weeks it wrote, or nil when nothing was sent: the gate was shut, the switch is off, or
    /// this build cannot name the trigger.
    static func write(
        _ why: Why, context: PhoneTierContext, coach: CoachCenter
    ) async -> [TrainingCoach.ProposedOutcome]? {
        let journal = context.journal
        guard journal.coachState.runsPlan, let trigger = trigger(why),
            await coach.gate(needs: [.training]) == .open, let consent = coach.consent.record
        else { return nil }
        var parts: [String: AttachedPart] = [:]
        for name in ["plan", "intake", "logs", "ledger"] {
            if let part = TrainingParts.part(name, journal: journal) { parts[name] = part }
        }
        guard parts["plan"] != nil else { return nil }
        let card = coach.card(hint: nil, thread: [], context: context)
        let input = TurnInput(
            callable: .coachTurn, ability: .talk, trigger: trigger, text: nil, card: card, parts: parts)
        let tools = HandlerTools { call, areas, _ in
            await TrainingCoach().tool(call, areas: areas, context: context)
        }
        var outcome: TurnOutcome?
        for await update in coach.client.run(input, consent: consent, tools: tools) {
            if case .finished(let done) = update { outcome = done }
        }
        guard let outcome else { return nil }
        coach.recordRead(outcome.read, at: journal.clock())
        guard outcome.reason == .ok, let reply = outcome.reply else { return nil }
        var done: [TrainingCoach.ProposedOutcome] = []
        // Only weeks: anything else a plan turn proposes waits for a turn the person started.
        for action in reply.actions where action.tool == "plan.setWeek" {
            done.append(await TrainingCoach.dispose(action, journal: journal))
        }
        return done
    }
}
