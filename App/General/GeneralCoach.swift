import CoachPhone
import Kit
import SwiftUI

// Owner 4. `talk.general`: the coach itself, and looser questions about the app from the cached guide. Also the
// two recoveries from a misroute.

@MainActor struct GeneralCoach: AbilityHandling {}

/// "Did you mean": each option sends the message again as that ability.
struct ClarifyCard: View {
    let question: String
    let options: [Ability]
    let messageID: String
    @Environment(ConversationModel.self) private var conversation

    var body: some View {
        CoachCard {
            Text(question.isEmpty ? "Did you mean:" : question).type(TypeScale.rowTitle)
            AdaptiveRow(spacing: Space.l) {
                ForEach(options, id: \.self) { ability in
                    Pill(Self.label(ability), filled: false) {
                        Task { await conversation.askClaude(messageID, ability: ability, trigger: .retry) }
                    }
                }
            }
        }
    }

    static func label(_ ability: Ability) -> String {
        switch ability {
        case .log: "Log it"
        case .ask, .look: "Ask about it"
        case .notes, .tags: "Tag it"
        default: "Talk about it"
        }
    }
}

/// Under a reply: "Ask Claude instead" on a phone reply, "Not what I meant" on Claude's.
struct ReplyRecovery: View {
    let message: CoachMessage
    @Environment(ConversationModel.self) private var conversation

    var body: some View { EmptyView() }
}
