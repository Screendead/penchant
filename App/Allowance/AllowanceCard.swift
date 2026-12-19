import CoachPhone
import Kit
import SwiftUI

// Owner 2. The allowance's three states: nothing, the quiet line above the composer, and the spent card; and the
// bar on Settings › Privacy. The server sends a band, never a count, so no number can be shown here.

/// Spent: the message is kept. "Keep it for tomorrow" leaves it waiting; "Discard" drops the wait.
struct AllowanceCard: View {
    let returns: Date?
    let messageID: String
    @Environment(JournalModel.self) private var journal
    @Environment(ConversationModel.self) private var conversation

    var body: some View {
        CoachCard {
            Text("That's today's Claude time.").type(TypeScale.rowTitle)
            if let returns { Text("It's back at \(journal.timeWords(returns)).").type(TypeScale.bodyL, .muted) }
            AdaptiveRow(spacing: Space.l) {
                Pill("Keep it for tomorrow", filled: false) {}
                QuietButton("Discard") { conversation.discardWaiting(messageID) }
            }
        }
    }
}

/// Under a fifth left: one line above the composer. Draws nothing otherwise.
struct AllowanceLine: View {
    @Environment(CoachCenter.self) private var coach

    var body: some View {
        if coach.allowance.nearlyDone {
            Text("Claude is nearly done for today.")
                .type(TypeScale.bodyS, .muted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Space.gutter)
                .padding(.top, Space.xs)
        }
    }
}

/// Settings › Privacy › Claude today: a plain bar in words.
struct ClaudeTodayRow: View {
    @Environment(CoachCenter.self) private var coach

    var body: some View {
        HStack {
            Text("Claude today").type(TypeScale.rowTitle)
            Spacer()
            Text(words).type(TypeScale.body, .muted)
        }
        .frame(minHeight: Sizes.hitTarget)
    }

    private var words: String {
        switch coach.allowance.band.level {
        case .plenty: "Plenty left"
        case .low: "Nearly done"
        case .spent: "Done for today"
        }
    }
}
