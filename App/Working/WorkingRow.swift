import CoachPhone
import Kit
import SwiftUI

// Owner 3. The working state inside the thread: status lines, elapsed seconds, Stop; the waiting-for-a-connection
// line under a kept message; and the card for a turn that failed, each reason in its own words.

struct WorkingRow: View {
    let turn: WorkingTurn
    @Environment(ConversationModel.self) private var conversation
    @Environment(JournalModel.self) private var journal

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            ForEach(Array(lines.enumerated()), id: \.offset) { Text($0.element).type(TypeScale.bodyL, .muted) }
            if !turn.prose.isEmpty { TranscriptLine(turn.prose, role: .coach) }
            QuietButton("Stop") { conversation.stop() }.accessibilityIdentifier("coach.stop")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var lines: [String] { turn.stages.isEmpty ? [WorkingWords.line(.routing)] : turn.stages.map(WorkingWords.line) }
}

enum WorkingWords {
    static func line(_ stage: Stage) -> String {
        switch stage {
        case .routing: "Reading your question"
        case .reading: "Reading"
        case .counting: "Counting"
        case .writing: "Writing"
        }
    }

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
        case .full: "That was too much to send."
        case .noKey, .apiError, .appCheck: "Claude can't be reached."
        case .enough: "That's today's Claude time."
        case .refusal, .unsafe: "Claude won't answer that."
        case .notAboutJournalOrApp: "That isn't about your journal or the app."
        case .unclear: "I didn't follow that."
        case .needsUpdate: "Update Penchant to do that."
        case .invalid, .other: "That didn't work."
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

    var body: some View {
        HStack(spacing: Space.m) {
            Text("Waiting for a connection").type(TypeScale.bodyS, .muted)
            if coach.reach.online { QuietButton("Send now") { Task { await conversation.sendWaiting(message.id) } } }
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
