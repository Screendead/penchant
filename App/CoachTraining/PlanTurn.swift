import CoachPhone
import Engine
import Foundation
import Store

/// The coach running the plan (`training.md` section 9): while "Let the coach run my plan" is on, a week it serves and
/// has not written is asked for when the app opens, when the switch goes on and when the setup questions are finished.
/// The week applies at once and lands in the conversation, with Undo.
@MainActor enum PlanTurn {
    static func attach(_ conversation: ConversationModel, _ coach: CoachCenter) {
        var asked: Set<String> = []
        Task { [weak conversation, weak coach] in
            await conversation?.journal.recordsLoaded()
            // Every tick of the consent and of the journal that could make a week due is read here.
            follow(settle: .seconds(1)) { [weak conversation, weak coach] in
                guard let conversation, let coach else { return false }
                _ = (due(conversation.journal), coach.consent.record)
                return true
            } then: { [weak conversation, weak coach] in
                guard let conversation, let coach, let week = due(conversation.journal), !asked.contains(week.text), coach.consent.ticked(.training)
                else { return }
                asked.insert(week.text)
                Task {
                    guard let blocks = await write(context: conversation.context, coach: coach) else {
                        // Nothing was sent (no connection, the day's allowance spent), so it is asked again when
                        // something changes. A turn that was sent and failed waits for the next launch.
                        asked.remove(week.text)
                        return
                    }
                    guard !blocks.isEmpty else { return }
                    conversation.append(.coach, blocks, answeredBy: .claude(.talk))
                    conversation.unseenReply = true
                }
            }
        }
    }

    /// The Monday of this week when the coach runs the plan and has not written it; the table serves it meanwhile.
    static func due(_ journal: JournalModel) -> DayKey? {
        let state = journal.coachState
        guard state.runsPlan, journal.trainingProfile != nil else { return nil }
        let monday = journal.today.monday
        return state.weeks.contains { $0.weekStart == monday.text } ? nil : monday
    }

    /// What the conversation shows of the weeks it wrote; empty when the turn wrote none, nil when nothing was sent.
    static func write(context: PhoneTierContext, coach: CoachCenter) async -> [CoachBlock]? {
        let journal = context.journal
        guard await coach.gate(needs: [.training]) == .open, let consent = coach.consent.record else { return nil }
        let parts = await TalkParts.parts(["trainingNow", "plan", "intake", "logs", "ledger"], journal: journal)
        guard parts["plan"] != nil else { return nil }
        let first = journal.coachState.weeks.isEmpty && journal.appState.intake.finishedAtMs != nil
        let card = coach.card(hint: nil, thread: [], context: context)
        let input = TurnInput(ability: .talk, trigger: first ? .intakeDone : .weekStart, text: nil, card: card, parts: parts)
        let tools = HandlerTools { call, areas, _ in await TalkParts.lookUp(call, areas: areas, journal: journal) }
        var outcome: TurnOutcome?
        for await update in coach.client.run(input, consent: consent, tools: tools) {
            if case .finished(let done) = update { outcome = done }
        }
        guard let outcome, outcome.reason != .offline else { return nil }
        coach.recordRead(outcome.read, at: journal.clock())
        guard outcome.reason == .ok, let reply = outcome.reply else { return [] }
        // Only weeks: anything else a plan turn proposes waits for a turn the person started.
        let weeks = reply.actions.filter { $0.tool == "plan.setWeek" }
        guard !weeks.isEmpty else { return [] }
        return await TalkReply.blocks(Reply(text: reply.text, actions: weeks), heard: "", messageID: "", context: context)
    }
}
