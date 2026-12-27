import Actions
import CoachPhone
import Engine
import Foundation
import Store

/// The coach speaking first (`lib/train/coach/proactive.dart` on `master`): about a session once the person has said how it
/// went, when a check-in it set comes due, and with the verdict on a week that is over. One at a time as the app opens, each
/// once, six a day at most, and never with the day's allowance nearly gone. What it changes lands with Undo; a turn that
/// fails says nothing and is tried again at the next open.
@MainActor enum CoachOpens {
    enum Due: Equatable {
        case session(logID: String)
        case checkIn(atMs: Int64)
        case week(DayKey)

        var trigger: Trigger {
            switch self {
            case .session: .afterSession
            case .checkIn: .checkInDue
            case .week: .weekReview
            }
        }

        /// The message's id, so the thread itself says what has been spoken of, on whichever phone.
        var id: String {
            switch self {
            case .session(let log): "after-\(log)"
            case .checkIn(let at): "checkin-\(at)"
            case .week(let week): "week-\(week.text)"
            }
        }
    }

    static let perDay = 6
    /// A session logged longer ago than this is not brought up.
    static let fresh: TimeInterval = 48 * 3600
    static let verdictMinute = 17 * 60

    // MARK: What is due

    /// The Monday of the week to grade: the one ending from its Sunday at 17:00, else the last one, however late the app is
    /// opened. Nil once graded, when the coach took the plan over after it, or when `held` says nothing was planned or done.
    static func weekToGrade(_ state: CoachState, now: Date, days: DayModel, held: (ClosedRange<String>) -> Bool) -> DayKey? {
        let monday = days.day(containing: now).monday
        let ending = now >= days.instant(monday.adding(days: 6), minute: verdictMinute)
        let week = ending ? monday : monday.adding(days: -7)
        let sunday = week.adding(days: 6)
        if state.verdicts.contains(where: { $0.week == week.text }) { return nil }
        if let taken = state.takenOverAtMs, days.day(containing: Date(timeIntervalSince1970: Double(taken) / 1000)) > sunday { return nil }
        return held(week.text...sunday.text) ? week : nil
    }

    static func weekToGrade(_ journal: JournalModel) -> DayKey? {
        let state = journal.coachState
        guard state.runsPlan, journal.trainingProfile != nil else { return nil }
        return weekToGrade(state, now: journal.clock(), days: journal.days) { week in
            state.ledger.contains { week.contains($0.ref.day) } || journal.sessionLogs.contains { !$0.isSnack && week.contains($0.plannedFor) }
        }
    }

    static func due(_ journal: JournalModel, said: Set<String>) -> Due? {
        let now = journal.clock(), state = journal.coachState
        let plan = state.runsPlan && journal.trainingProfile != nil
        // A turn before the person has said how it went would answer the session unheard.
        let waiting = journal.needs.needs.contains { $0.kind == .sessionFeedback && !SessionDebrief.passedOver($0.id.subject, journal) }
        var due: [Due] = []
        if plan, !waiting {
            let since = Int64((now.timeIntervalSince1970 - fresh) * 1000)
            let newest = journal.sessionLogs.filter { !$0.isSnack && $0.outcome != .skipped && ($0.loggedAtMs ?? 0) >= since }
                .max { ($0.loggedAtMs ?? 0) < ($1.loggedAtMs ?? 0) }
            if let newest { due.append(.session(logID: newest.id)) }
        }
        // One the person asked for comes whoever runs the plan.
        if let at = state.checkIns.map(\.atMs).filter({ $0 <= Int64(now.timeIntervalSince1970 * 1000) }).min() { due.append(.checkIn(atMs: at)) }
        if !waiting, let week = weekToGrade(journal) { due.append(.week(week)) }
        return due.first { !said.contains($0.id) }
    }

    /// It asked them something today and they have said nothing since: a grade given now would talk over the answer.
    static func waitsForAnAnswer(_ conversation: ConversationModel) -> Bool {
        guard let last = conversation.messages.last, last.from == .coach, ["after-", "checkin-"].contains(where: last.id.hasPrefix) else { return false }
        return conversation.journal.days.day(containing: last.at) == conversation.journal.today
    }

    // MARK: Saying it

    /// Speaks as something comes due while the app is open, and at each return to it (`open`).
    static func attach(_ conversation: ConversationModel, _ coach: CoachCenter, busy: @escaping @MainActor () -> Bool) {
        Task { [weak conversation, weak coach] in
            await conversation?.journal.recordsLoaded()
            follow(settle: .seconds(1)) { [weak conversation, weak coach] in
                guard let conversation, let coach else { return false }
                _ = (due(conversation.journal, said: []), coach.consent.record, conversation.working == nil)
                return true
            } then: { [weak conversation, weak coach] in
                guard let conversation, let coach else { return }
                Task { await open(conversation, coach, busy: busy) }
            }
        }
    }

    private static var speaking = false

    static func open(
        _ conversation: ConversationModel, _ coach: CoachCenter, defaults: UserDefaults = .standard, busy: @MainActor () -> Bool = { false }
    ) async {
        let journal = conversation.journal
        let key = "coach.opened.\(journal.uid)", today = journal.today.text
        let tried = defaults.dictionary(forKey: key)?[today] as? Int ?? 0
        // This phone's own list too: the thread may not be back yet, or may have been cleared.
        let saidKey = "coach.said.\(journal.uid)", said = defaults.stringArray(forKey: saidKey) ?? []
        guard !speaking, !conversation.opening, !busy(), conversation.working == nil, tried < perDay, coach.allowance.band.level == .plenty,
            coach.consent.ticked(.training), let due = due(journal, said: Set(conversation.messages.map(\.id) + said))
        else { return }
        if case .week = due, waitsForAnAnswer(conversation) { return }
        speaking = true
        conversation.opening = true
        defer {
            speaking = false
            conversation.opening = false
        }
        guard let blocks = await speak(due, conversation, coach) else { return }
        defaults.set([today: tried + 1], forKey: key)
        guard !blocks.isEmpty else { return }
        defaults.set(Array((said + [due.id]).suffix(40)), forKey: saidKey)
        conversation.append(.coach, blocks, answeredBy: .claude(.talk), id: due.id)
        conversation.unseenReply = true
        if case .checkIn(let at) = due {
            _ = try? await journal.runner.run(CoachCheckInDrop.self, .init(at: at), ctx: journal.context(via: .coach), confirmed: true)
        }
    }

    /// What it said and changed; empty when the turn failed, nil when nothing was sent.
    private static func speak(_ due: Due, _ conversation: ConversationModel, _ coach: CoachCenter) async -> [CoachBlock]? {
        let context = conversation.context, journal = context.journal
        await RecordKeeper.beforeTurn(journal, conversation)
        let parts = await TalkParts.parts(
            ["habits", "foodToday", "trainingNow", "plan", "intake", "logs", "ledger", "remembered", "coachBook", "outsideTraining"], journal: journal)
        guard let outcome = await coach.own(due.trigger, parts: parts, thread: conversation.messages, context: context) else { return nil }
        guard outcome.reason == .ok, let reply = outcome.reply else { return [] }
        return await TalkReply.blocks(reply, heard: "", messageID: due.id, context: context)
    }
}

extension CoachCenter {
    /// A turn of the coach's own, with no words from the person; nil when nothing was sent.
    func own(_ trigger: Trigger, parts: [String: AttachedPart], thread: [CoachMessage] = [], context: PhoneTierContext) async -> TurnOutcome? {
        guard await gate(needs: [.training]) == .open, let consent = consent.record else { return nil }
        let journal = context.journal
        let input = TurnInput(ability: .talk, trigger: trigger, text: nil, card: card(hint: nil, thread: thread, context: context), parts: parts)
        let tools = HandlerTools { call, areas, _ in await TalkParts.lookUp(call, areas: areas, journal: journal) }
        var outcome: TurnOutcome?
        for await update in client.run(input, consent: consent, tools: tools) {
            if case .finished(let done) = update { outcome = done }
        }
        guard let outcome, outcome.reason != .offline else { return nil }
        allowance.band = outcome.band
        recordRead(outcome.read, at: journal.clock())
        return outcome
    }
}
