import CoachPhone
import Engine
import Foundation
import Store

/// The coach running the plan (`training.md` section 9): while "Let the coach run my plan" is on, a week it serves and
/// has not written is asked for, once, when the app opens, when the switch goes on or when the setup questions are
/// finished. The week applies at once and lands in the conversation, with Undo. One that was sent and did not come is said
/// there, with a way to ask again, and one taken back is not written again unasked; the programme's own week stands
/// meanwhile.
@MainActor enum PlanTurn {
    static func attach(_ conversation: ConversationModel, _ coach: CoachCenter, defaults: UserDefaults = .standard) {
        let key = "plan.asked.\(conversation.journal.uid)"
        var asking = false
        Task { [weak conversation, weak coach] in
            await conversation?.journal.recordsLoaded()
            // Every tick of the consent and of the journal that could make a week due is read here.
            follow(settle: .seconds(1)) { [weak conversation, weak coach] in
                guard let conversation, let coach else { return false }
                _ = (due(conversation.journal), coach.consent.record)
                // Switched on again, it is asked again.
                if !conversation.journal.coachState.runsPlan { defaults.removeObject(forKey: key) }
                return true
            } then: { [weak conversation, weak coach] in
                guard let conversation, let coach, let week = due(conversation.journal), defaults.string(forKey: key) != week.text,
                    !asking, coach.consent.ticked(.training)
                else { return }
                asking = true
                Task {
                    defer { asking = false }
                    // Nil: nothing was sent (no connection, the day's allowance spent), so it is asked again when something
                    // changes.
                    guard let blocks = await write(context: conversation.context, coach: coach) else { return }
                    defaults.set(week.text, forKey: key)
                    conversation.append(.coach, blocks, answeredBy: .claude(.talk))
                    conversation.unseenReply = true
                }
            }
        }
    }

    // MARK: A week that did not come

    static let again = "Write this week's plan"
    static let notWritten = "This week's plan isn't written."

    static func failure(_ reason: Reason?) -> [CoachBlock] {
        let why = reason.map(WorkingWords.failure) ?? ""
        return [
            CoachBlock(.text([notWritten, why, "You're on the programme's week until it is."].filter { !$0.isEmpty }.joined(separator: " "))),
            CoachBlock(.replies([again])),
        ]
    }

    /// The tap on `again`: the same turn, asked for in the thread.
    static func retry(_ conversation: ConversationModel) async {
        guard let coach = conversation.coach, conversation.working == nil else { return }
        let id = conversation.append(.person, [CoachBlock(.text(again))])
        conversation.hold(WorkingTurn(messageID: id, prose: "This takes about a minute."))
        let blocks = due(conversation.journal) == nil ? [CoachBlock(.text("It's written."))] : await write(context: conversation.context, coach: coach)
        conversation.hold(nil)
        conversation.append(.coach, blocks ?? failure(coach.reach.online ? nil : .offline), answeredBy: .claude(.talk), answers: id)
    }

    /// The Monday of this week when the coach runs the plan and has written neither it nor the next; the table serves it
    /// meanwhile.
    static func due(_ journal: JournalModel) -> DayKey? {
        journal.trainingProfile == nil ? nil : due(journal.coachState, today: journal.today)
    }

    static func due(_ state: CoachState, today: DayKey) -> DayKey? {
        guard state.runsPlan else { return nil }
        let monday = today.monday
        // A session skipped or moved by hand copies the programme's week, set at 0: the coach has still to write it. Late
        // in a week it may write the next one instead, and that will do.
        return state.weeks.contains { $0.weekStart >= monday.text && $0.setAtMs > 0 } ? nil : monday
    }

    /// What the conversation shows of the weeks it wrote, or that it wrote none; nil when nothing was sent.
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
        guard outcome.reason == .ok, let reply = outcome.reply else { return failure(outcome.reason == .ok ? nil : outcome.reason) }
        // Only weeks: anything else a plan turn proposes waits for a turn the person started.
        let weeks = reply.actions.filter { $0.tool == "plan.setWeek" }
        guard !weeks.isEmpty else { return failure(nil) }
        return await TalkReply.blocks(Reply(text: reply.text, actions: weeks), heard: "", messageID: "", context: context)
    }
}
