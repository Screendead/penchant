import CoachPhone
import Kit
import SwiftUI

// The working state inside the thread: the lens, one word, Stop; the waiting-for-a-connection line under a kept
// message; and the card for a turn that failed, each reason in its own words.

struct WorkingRow: View {
    let turn: WorkingTurn
    @Environment(ConversationModel.self) private var conversation

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            if !turn.prose.isEmpty { TranscriptLine(turn.prose, role: .coach) }
            ForEach(turn.blocks) { BlockView(block: $0) }
            LensWorking(word: WorkingWords.waiting) { conversation.stop() }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // The reply takes the row's place at once: a fade would leave the row over the reply's text.
        .transition(.identity)
        .onAppear { AccessibilityNotification.Announcement(WorkingWords.waiting).post() }
    }
}

enum WorkingWords {
    /// The conversation's one waiting state, whatever the turn is doing.
    static let waiting = "Thinking"

    /// A long turn's stages, on its own page.
    static func line(_ stage: Stage) -> String {
        switch stage {
        case .routing: "Thinking"
        case .reading: "Reading"
        case .counting: "Counting"
        case .writing: "Writing"
        }
    }

    /// Words for every reason a turn can end on. `.other` is only for the truly unknown.
    static func failure(_ reason: Reason) -> String {
        switch reason {
        case .ok, .stopped: ""
        case .unverified, .guest: "Claude needs a verified account."
        case .noConsent: "Your coach can't read your journal yet."
        case .areaMissing: "That needs something you haven't allowed."
        case .offline: "Waiting for a connection."
        case .timeout: "That took too long."
        case .busy: "Claude is busy."
        case .full: "That's too much to send at once."
        case .noKey, .apiError, .appCheck: "The coach isn't working right now."
        case .enough: "You've used today's Claude time."
        case .refusal, .unsafe: "Claude won't answer that."
        case .notAboutJournalOrApp: "That isn't about your journal or the app."
        case .unclear: "Claude didn't follow that."
        case .needsUpdate: "Update Penchant to do that."
        case .invalid: "That message can't be sent."
        case .other: "That didn't work."
        }
    }

    /// Whether sending the same message again could help.
    static func retries(_ reason: Reason) -> Bool {
        switch reason {
        case .timeout, .busy, .apiError, .other, .noKey, .appCheck: true
        default: false
        }
    }
}

/// A kept message's line, with "Try again" once a connection is back.
struct WaitingLine: View {
    let message: CoachMessage
    @Environment(CoachCenter.self) private var coach
    @Environment(ConversationModel.self) private var conversation
    @State private var online: Bool?

    var body: some View {
        let back = online ?? coach.reach.online
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.m) { line(back) }
            VStack(alignment: .trailing, spacing: Space.xs) { line(back) }
        }
        // `reach` is not observable, so its changes are read here.
        .task { for await now in coach.reach.changes() { online = now } }
    }

    @ViewBuilder private func line(_ back: Bool) -> some View {
        Text(back ? "Your words are kept." : "You’re offline. Your words are kept.").type(TypeScale.bodyS, .muted)
        if back {
            QuietButton("Try again") { Task { await conversation.sendWaiting(message.id) } }
                .accessibilityIdentifier("coach.sendNow")
        }
    }
}

/// A turn that failed or was gated: the reason's words and its way forward.
struct FailureCard: View {
    let reason: Reason
    let messageID: String?
    @Environment(ConversationModel.self) private var conversation

    var body: some View {
        CoachCard {
            Text(WorkingWords.failure(reason)).type(TypeScale.rowTitle)
            // They may have been logging: a question needs no telling.
            if WorkingWords.retries(reason), let messageID, let words = conversation.words(of: messageID), !WordsParser.asks(words) {
                Text("Nothing was logged.").type(TypeScale.bodyL, .muted)
            }
            if let messageID, WorkingWords.retries(reason) {
                Pill("Try again", filled: false) { Task { await conversation.askClaude(messageID, trigger: .retry) } }
            }
        }
    }
}

/// Claude answers only a verified email, and that happens in the mail: the card asks again each time the app comes
/// back, and once it is verified the message goes by itself.
struct VerifyCard: View {
    let block: CoachBlock
    @Environment(AppModel.self) private var app
    @Environment(JournalModel.self) private var journal
    @Environment(ConversationModel.self) private var conversation
    @Environment(\.scenePhase) private var scenePhase
    @State private var sent: Bool?
    @State private var busy = false

    var body: some View {
        CoachCard {
            if journal.account.emailVerified {
                Text("Your email is verified.").type(TypeScale.body, .muted)
                if let held { Pill("Try again", filled: false) { Task { await conversation.askClaude(held, trigger: .retry) } } }
            } else {
                Text(WorkingWords.failure(.unverified)).type(TypeScale.rowTitle)
                if let sent {
                    Text(sent ? "Sent. Open the link in the email." : "That didn't send. Try again.")
                        .type(TypeScale.bodyL, sent ? .text : .danger)
                }
                Pill(sent == nil ? "Verify your email" : "Send the link again", filled: true) {
                    guard !busy else { return }
                    busy = true
                    Task {
                        if await !verified() { sent = await app.sendVerificationEmail() }
                        busy = false
                    }
                }
            }
        }
        .task(id: scenePhase) { if scenePhase == .active { _ = await verified() } }
    }

    /// The message this card answers, while nothing has been said since: an older one may be out of date.
    private var held: String? {
        guard conversation.working == nil, let last = conversation.messages.last,
            last.blocks.contains(where: { $0.id == block.id })
        else { return nil }
        return last.answers
    }

    private func verified() async -> Bool {
        guard !journal.account.emailVerified else { return true }
        guard await app.checkEmailVerified() else { return false }
        if let held { Task { await conversation.askClaude(held, trigger: .retry) } }
        return true
    }
}
