import CoachPhone
import Foundation
import Kit
import SwiftUI

// Owner 2. The allowance's three states: nothing, the quiet line above the composer, and the spent card; and the
// line on Settings › Privacy. The server sends a band, never a count, so no number can be shown here. A kept message
// sends through the spine's `KeptSends`, never from here.

/// Spent: the message waits for the allowance only if the person keeps it.
struct AllowanceCard: View {
    let returns: Date?
    let messageID: String
    @State private var discarded = false
    @Environment(JournalModel.self) private var journal
    @Environment(ConversationModel.self) private var conversation

    var body: some View {
        let back = Allowance.back(returns, now: journal.clock())
        CoachCard {
            Text("That's today's Claude time.").type(TypeScale.rowTitle)
            if let until = keptUntil {
                Text("Kept. It sends at \(journal.timeWords(until)).").type(TypeScale.bodyL, .muted)
                QuietButton("Discard") { discard() }
            } else if sent {
                Text("Sent.").type(TypeScale.bodyL, .muted)
            } else if discarded {
                Text("Not sent.").type(TypeScale.bodyL, .muted)
            } else {
                Text("It's back at \(journal.timeWords(back)).").type(TypeScale.bodyL, .muted)
                AdaptiveRow(spacing: Space.l) {
                    Pill("Keep it for tomorrow", filled: false) { conversation.keep(messageID, until: back) }
                    QuietButton("Discard") { discard() }
                }
            }
        }
    }

    private var keptUntil: Date? {
        guard let message = conversation.messages.first(where: { $0.id == messageID }),
            message.waitingSince != nil
        else { return nil }
        return message.keptUntil
    }

    /// Some reply to the message is not a spent card: it went through.
    private var sent: Bool {
        conversation.messages.contains { reply in
            reply.answers == messageID
                && !reply.blocks.contains { if case .gate(.spent) = $0.kind { true } else { false } }
        }
    }

    private func discard() {
        discarded = true
        conversation.discardWaiting(messageID)
    }
}

/// Under a fifth left: one line above the composer.
struct AllowanceLine: View {
    @Environment(CoachCenter.self) private var coach
    @Environment(JournalModel.self) private var journal

    var body: some View {
        if Allowance.level(coach.allowance.band, now: journal.clock()) == .low {
            Text("Claude is nearly done for today.")
                .type(TypeScale.bodyS, .muted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Space.gutter)
                .padding(.top, Space.xs)
        }
    }
}

/// Settings › Privacy › Claude today, in words.
struct ClaudeTodayRow: View {
    @Environment(CoachCenter.self) private var coach
    @Environment(JournalModel.self) private var journal

    var body: some View {
        HStack {
            Text("Claude today").type(TypeScale.rowTitle)
            Spacer()
            Text(words).type(TypeScale.body, .muted)
        }
        .frame(minHeight: Sizes.hitTarget)
        .accessibilityElement(children: .combine)
    }

    private var words: String {
        let band = coach.allowance.band
        let now = journal.clock()
        switch Allowance.level(band, now: now) {
        case .spent: return "Back at \(journal.timeWords(Allowance.back(band.returns, now: now)))"
        case .low: return "Under a fifth left"
        case .plenty:
            switch band.share {
            case "twoThirds": return "About two thirds left"
            case "oneThird": return "About a third left"
            default: return "Plenty left"
            }
        }
    }
}

enum Allowance {
    /// The band as it stands now: a spent band whose return time has passed is no longer spent, though the server
    /// has not said so yet.
    static func level(_ band: AllowanceBand, now: Date) -> AllowanceBand.Level {
        guard band.level == .spent, let returns = band.returns, returns <= now else { return band.level }
        return .plenty
    }

    /// When the allowance is back: the server's time, else the next UTC midnight, when the server's day turns.
    static func back(_ returns: Date?, now: Date) -> Date {
        if let returns { return returns }
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        return utc.nextDate(after: now, matching: DateComponents(hour: 0, minute: 0, second: 0), matchingPolicy: .nextTime)
            ?? now.addingTimeInterval(24 * 3600)
    }
}
