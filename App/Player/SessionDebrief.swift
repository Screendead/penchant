import CoachPhone
import Engine
import Kit
import Store
import SwiftUI

/// What the coach made of one session: its message, asked for by the coach's own open (`CoachOpens`) while it runs the plan,
/// and here when the person asks.
@MainActor @Observable final class SessionDebrief {
    static let shared = SessionDebrief()
    private var asking: Set<String> = []
    private var failures: [String: Reason] = [:]

    enum Stage: Equatable {
        /// No coach to ask, or the session is too old to ask about.
        case none
        case ask, waiting
        case failed(Reason)
        case reply
    }

    static func id(_ logID: String) -> String { CoachOpens.Due.session(logID: logID).id }

    static func message(_ log: SessionLog, _ conversation: ConversationModel) -> CoachMessage? {
        conversation.messages.first { $0.id == id(log.id) }
    }

    /// The person has said something about it, by the questions or by the check-in from before them.
    static func said(_ log: SessionLog) -> Bool {
        log.feedback != nil || log.note != nil || log.effort != nil || log.feltAfter != nil
    }

    func stage(_ log: SessionLog, _ conversation: ConversationModel, _ coach: CoachCenter, now: Date) -> Stage {
        if Self.message(log, conversation) != nil { return .reply }
        if asking.contains(log.id) || conversation.opening { return .waiting }
        if let failure = failures[log.id] { return .failed(failure) }
        let age = log.loggedAt.map { now.timeIntervalSince($0) } ?? .infinity
        return coach.consent.ticked(.training) && log.outcome != .skipped && !log.isSnack && age < 27 * 86_400 ? .ask : .none
    }

    func ask(_ log: SessionLog, _ conversation: ConversationModel, _ coach: CoachCenter) async {
        guard asking.insert(log.id).inserted else { return }
        failures[log.id] = nil
        defer { asking.remove(log.id) }
        while conversation.opening { try? await Task.sleep(for: .milliseconds(200)) }
        guard Self.message(log, conversation) == nil else { return }
        conversation.opening = true
        defer { conversation.opening = false }
        let context = conversation.context, journal = context.journal
        await RecordKeeper.beforeTurn(journal, conversation)
        let parts = TrainingParts.debriefing(log.id, await TalkParts.parts(TalkCoach.always, journal: journal))
        guard let outcome = await coach.own(.afterSession, parts: parts, thread: conversation.messages, context: context) else {
            failures[log.id] = .offline
            return
        }
        guard outcome.reason == .ok, let reply = outcome.reply else {
            failures[log.id] = outcome.reason == .ok ? .other : outcome.reason
            return
        }
        let blocks = await TalkReply.blocks(reply, heard: "", messageID: Self.id(log.id), context: context)
        conversation.append(.coach, blocks, answeredBy: .claude(.talk), id: Self.id(log.id))
    }

    // MARK: Passed over

    /// Left with the questions unanswered: the coach may still look at the session.
    static func passOver(_ logID: String, _ journal: JournalModel) {
        let key = "debrief.passed.\(journal.uid)", had = UserDefaults.standard.stringArray(forKey: key) ?? []
        UserDefaults.standard.set(Array((had.filter { $0 != logID } + [logID]).suffix(20)), forKey: key)
    }

    static func passedOver(_ logID: String?, _ journal: JournalModel) -> Bool {
        logID.map { (UserDefaults.standard.stringArray(forKey: "debrief.passed.\(journal.uid)") ?? []).contains($0) } ?? false
    }
}

/// A session's debrief: the coach's words with what it changed, or the wait for them, or a way to ask; what the person said;
/// and the next session.
struct DebriefPage: View {
    let log: SessionLog
    let change: () -> Void
    let done: () -> Void
    @Environment(JournalModel.self) private var journal
    @Environment(ConversationModel.self) private var conversation
    @Environment(CoachCenter.self) private var coach
    @Environment(Navigator.self) private var navigator

    var body: some View {
        let facts = SessionFacts(log, pounds: journal.sessionPerson.inPounds)
        let stage = SessionDebrief.shared.stage(log, conversation, coach, now: journal.clock())
        FlowPage(
            title(stage, facts), eyebrow: stage == .reply || stage == .waiting ? "Your coach on \(facts.title)" : facts.title,
            leave: FlowAction("Done", action: done), primary: primary(stage)
        ) {
            VStack(alignment: .leading, spacing: Space.xl) {
                DebriefWords(log: log)
                SessionAnswers(log: log, change: stage == .waiting ? nil : change)
                if stage == .reply, let next { NextSession(session: next) }
            }
        }
        // The reply lands while this page waits for it.
        .onChange(of: conversation.unseenReply, initial: true) { conversation.unseenReply = false }
    }

    private func title(_ stage: SessionDebrief.Stage, _ facts: SessionFacts) -> String {
        switch stage {
        case .reply: "Your debrief"
        case .waiting: "Reading your session"
        case .ask, .failed, .none: SessionDebrief.said(log) ? "Saved" : facts.headline
        }
    }

    private func primary(_ stage: SessionDebrief.Stage) -> FlowAction? {
        let ask = { (words: String) in FlowAction(words) { Task { await SessionDebrief.shared.ask(log, conversation, coach) } } }
        return switch stage {
        case .ask: ask("Ask for your debrief")
        case .failed(let reason) where reason != .enough: ask("Try again")
        case .reply:
            FlowAction("Reply") {
                navigator.endFlow()
                navigator.openCoach(.typing)
            }
        case .failed, .waiting, .none: nil
        }
    }

    private var next: ScheduledSession? {
        let logged = Set(journal.sessionLogs.compactMap(\.ref))
        return journal.scheduled(count: 14).first { $0.ref.map { !logged.contains($0) } ?? true }
    }
}

/// The coach's message about a session where it stands on a page: its words and its changes, each with Undo.
struct DebriefWords: View {
    let log: SessionLog
    @Environment(JournalModel.self) private var journal
    @Environment(ConversationModel.self) private var conversation
    @Environment(CoachCenter.self) private var coach

    var body: some View {
        switch SessionDebrief.shared.stage(log, conversation, coach, now: journal.clock()) {
        case .reply:
            VStack(alignment: .leading, spacing: Space.m) { ReplyView(blocks: SessionDebrief.message(log, conversation)?.blocks ?? []) }
        case .waiting: LensWorking(word: WorkingWords.waiting)
        case .failed(let reason): Text(WorkingWords.failure(reason)).type(TypeScale.bodyL)
        case .ask, .none: EmptyView()
        }
    }
}

/// What the person said about a session, and the way to say it or change it.
struct SessionAnswers: View {
    let log: SessionLog
    let change: (() -> Void)?
    @Environment(JournalModel.self) private var journal

    var body: some View {
        let steps = log.served?.spec.steps ?? [], name = journal.variantName(in: [log])
        let phrases = FeedbackWords.phrases(log.feedback ?? SessionFeedback()) { i in steps.indices.contains(i) ? steps[i].name ?? name(steps[i].variant) : nil }
            + [log.effort.map { "\(EffortWord(borg: $0).rawValue.capitalizedFirst) effort" }, log.feltAfter.map { "\($0.rawValue.capitalizedFirst) after" }]
            .compactMap(\.self)
        VStack(alignment: .leading, spacing: Space.s) {
            GroupLabel("What you said")
            if !phrases.isEmpty { WordFlow(spacing: Space.xs) { ForEach(phrases, id: \.self) { Chip($0) } } }
            if let note = log.note { Text("“\(note)”").type(TypeScale.bodyL).fixedSize(horizontal: false, vertical: true) }
            if let change { QuietButton(phrases.isEmpty && log.note == nil ? "Say how it went" : "Change your answers", ink: .text, action: change) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The session after this one: its name, when, and its strip.
struct NextSession: View {
    let session: ScheduledSession
    @Environment(JournalModel.self) private var journal

    var body: some View {
        let day = journal.days.day(containing: session.at)
        VStack(alignment: .leading, spacing: Space.xs) {
            GroupLabel("Next")
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(session.plan.title).type(TypeScale.rowTitle)
                Text("\(day == journal.today ? "Today" : journal.dayWords(day)) \u{00B7} \(journal.timeWords(session.at)) \u{00B7} \(session.plan.minutes) min")
                    .type(TypeScale.body, .muted)
                StepStrip(plan: session.plan)
            }
            .padding(Space.m).frame(maxWidth: .infinity, alignment: .leading).card(.tile)
            .accessibilityElement(children: .combine)
        }
    }
}
