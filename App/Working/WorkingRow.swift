import CoachPhone
import Kit
import SwiftUI

// The working state inside the thread: the lens, one word, Stop; the waiting-for-a-connection line under a kept
// message; and the card for a turn that failed, each reason in its own words.

struct WorkingRow: View {
    let turn: WorkingTurn
    @Environment(ConversationModel.self) private var conversation
    @Environment(JournalModel.self) private var journal
    @State private var announcedAt: Date?

    /// VoiceOver hears a new line at most this often.
    static let announceEvery: TimeInterval = 5

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            if !turn.prose.isEmpty { TranscriptLine(turn.prose, role: .coach) }
            LensWorking(word: WorkingWords.line(turn.stages.last ?? .routing)) { conversation.stop() }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // The reply takes the row's place at once: a fade would leave the row over the reply's text.
        .transition(.identity)
        .onChange(of: turn.stages.count) { announce() }
    }

    private func announce() {
        let now = journal.clock()
        if let announcedAt, now.timeIntervalSince(announcedAt) < Self.announceEvery { return }
        announcedAt = now
        AccessibilityNotification.Announcement(WorkingWords.line(turn.stages.last ?? .routing)).post()
    }
}

enum WorkingWords {
    static func line(_ stage: Stage) -> String {
        switch stage {
        case .routing: "Thinking"
        case .reading: "Reading"
        case .counting: "Counting"
        case .writing: "Writing"
        }
    }

    static func seconds(since start: Date, now: Date) -> Int { max(0, Int(now.timeIntervalSince(start))) }

    /// Words for every reason a turn can end on. `.other` is only for the truly unknown.
    static func failure(_ reason: Reason) -> String {
        switch reason {
        case .ok, .clarify, .stopped: ""
        case .unverified, .guest: "Claude needs a verified account."
        case .noConsent: "Your coach can't read your journal yet."
        case .areaMissing: "That needs something you haven't allowed."
        case .offline: "Waiting for a connection."
        case .timeout: "That took too long."
        case .busy: "Claude is busy."
        case .full: "That's too much to send at once."
        case .noKey, .apiError, .appCheck: "Claude can't be reached."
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

/// A kept message's line, with "Send now" once a connection is back.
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
        Text(back ? "Not sent" : "Waiting for a connection").type(TypeScale.bodyS, .muted)
        if back {
            QuietButton("Send now") { Task { await conversation.sendWaiting(message.id) } }
                .accessibilityIdentifier("coach.sendNow")
        }
    }
}

/// A turn that failed or was gated: the reason's words and its way forward.
struct FailureCard: View {
    let reason: Reason
    let messageID: String?
    @Environment(ConversationModel.self) private var conversation
    @Environment(Navigator.self) private var navigator

    var body: some View {
        CoachCard {
            Text(WorkingWords.failure(reason)).type(TypeScale.rowTitle)
            if reason == .unverified || reason == .guest {
                Pill("Verify", filled: true) { navigator.start(.needs) }
            } else if let messageID, WorkingWords.retries(reason) {
                Pill("Try again", filled: false) { Task { await conversation.askClaude(messageID, trigger: .retry) } }
            }
        }
    }
}
