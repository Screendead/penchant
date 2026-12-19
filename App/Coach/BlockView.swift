import Kit
import SwiftUI

/// One block of a message. A case per `CoachBlock.Kind`; taps go through `ConversationModel` (`undo`, `confirm`,
/// `open`, `send`).
struct BlockView: View {
    let block: CoachBlock
    @Environment(ConversationModel.self) private var conversation

    var body: some View {
        switch block.kind {
        case .text(let words): Text(words).type(TypeScale.body)
        case .receipt(let words, _, _): Text(words).type(TypeScale.body)
        case .review(let heard, _): Text(heard).type(TypeScale.body)
        case .confirm(let proposal): Text(proposal.line).type(TypeScale.body)
        case .link(let label, _, _): Text(label).type(TypeScale.label)
        case .stat(let words): Text(words).type(TypeScale.body)
        case .replies(let options): Text(options.joined(separator: " · ")).type(TypeScale.label)
        case .flow(let label, _): Text(label).type(TypeScale.label)
        case .checkIn: Text("Check-in").type(TypeScale.label)
        case .day(let day): Text(day.text).type(TypeScale.label)
        case .needs: Text("Needs").type(TypeScale.label)
        case .guide(let title, let body, _): Text(title + "\n" + body).type(TypeScale.body)
        case .notice(let words): Text(words).type(TypeScale.body, .muted)
        }
    }
}
