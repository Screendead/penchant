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
                _ = (due(conversation.journal), coach.consent.record, conversation.journal.inSession)
                // Switched on again, it is asked again.
                if !conversation.journal.coachState.runsPlan { defaults.removeObject(forKey: key) }
                return true
            } then: { [weak conversation, weak coach] in
                guard let conversation, let coach, let week = due(conversation.journal), defaults.string(forKey: key) != week.text,
                    !asking, conversation.journal.live?() == nil, coach.consent.ticked(.training)
                else { return }
                asking = true
                Task {
                    defer { asking = false }
                    // Nil: nothing was sent (no connection, the day's allowance spent), so it is asked again when something
                    // changes.
                    guard let blocks = await write(week, conversation, coach) else { return }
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
        let blocks: [CoachBlock]? =
            if let week = due(conversation.journal) { await write(week, conversation, coach) } else { [CoachBlock(.text("It's written."))] }
        conversation.hold(nil)
        conversation.append(.coach, blocks ?? failure(coach.reach.online ? nil : .offline), answeredBy: .claude(.talk), answers: id)
    }

    /// The Monday of the week to write when the coach runs the plan and has not: this week, or from its Sunday at 17:00 the
    /// next, beside the week's grade (`weekToPlanAt`). The table serves it meanwhile.
    static func due(_ journal: JournalModel) -> DayKey? {
        guard journal.trainingProfile != nil else { return nil }
        let monday = journal.today.monday
        let ending = journal.clock() >= journal.days.instant(monday.adding(days: 6), minute: CoachOpens.verdictMinute)
        return due(journal.coachState, monday: ending ? monday.adding(days: 7) : monday)
    }

    static func due(_ state: CoachState, monday: DayKey) -> DayKey? {
        guard state.runsPlan else { return nil }
        // A session skipped or moved by hand copies the programme's week, set at 0: the coach has still to write it. Late
        // in a week it may write the next one instead, and that will do.
        return state.weeks.contains { $0.weekStart >= monday.text && $0.setAtMs > 0 } ? nil : monday
    }

    /// What the conversation shows of the week it wrote and whatever else it changed for it (a block, a note, a question), or
    /// that it wrote none; nil when nothing was sent.
    static func write(_ week: DayKey, _ conversation: ConversationModel, _ coach: CoachCenter) async -> [CoachBlock]? {
        let context = conversation.context, journal = context.journal
        var parts = await TalkParts.parts(TalkCoach.always, journal: journal)
        guard var plan = parts["plan"], case .object(var o) = plan.value else { return nil }
        o["weekToWrite"] = .string(week.text)
        plan.value = .object(o)
        parts["plan"] = plan
        let first = journal.coachState.weeks.isEmpty && journal.appState.intake.finishedAtMs != nil
        guard let outcome = await coach.own(first ? .intakeDone : .weekStart, parts: parts, thread: conversation.messages, context: context) else { return nil }
        guard outcome.reason == .ok, let reply = outcome.reply else { return failure(outcome.reason == .ok ? nil : outcome.reason) }
        guard reply.actions.contains(where: { $0.tool == "plan.setWeek" }) else { return failure(nil) }
        // A session begun meanwhile is finished before the week that may replace it lands.
        while journal.live?() != nil { try? await Task.sleep(for: .seconds(5)) }
        return await TalkReply.blocks(reply, heard: "", messageID: "", context: context)
    }
}
