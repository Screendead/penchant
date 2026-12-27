import CoachPhone
import Kit
import SwiftUI

/// The coach from inside a session, listening at once: what has been said since the session opened, four quick replies and
/// the input. What it changes lands in the steps still ahead.
struct PlayerCoachPage: View {
    let back: () -> Void
    @Environment(ConversationModel.self) private var conversation
    @Environment(JournalModel.self) private var journal
    @Environment(SessionHost.self) private var host
    @State private var opened: Date?

    /// The label and the words sent.
    private static let quick = [
        ("Too heavy", "This is too heavy."), ("Too easy", "This is too easy."), ("Add a set", "Add a set."),
        ("Something hurts", "Something hurts on this one."),
    ]

    var body: some View {
        @Bindable var conversation = conversation
        let since = host.run?.startedAt ?? opened ?? .distantFuture
        let shown = conversation.shown.filter { $0.at >= since }
        VStack(spacing: 0) {
            HStack {
                BackButton(action: back)
                Spacer()
            }
            .overlay { Text("Your coach").type(TypeScale.displayM).accessibilityAddTraits(.isHeader) }
            .padding(.horizontal, Space.gutter)
            ScrollView {
                VStack(alignment: .leading, spacing: Space.l) {
                    ForEach(shown) { MessageView(message: $0, last: $0.id == shown.last?.id) }
                    if let working = conversation.working { WorkingRow(turn: working) }
                }
                .padding(Space.gutter)
            }
            .defaultScrollAnchor(.bottom)
            .scrollDismissesKeyboard(.interactively)
            VStack(spacing: Space.s) {
                if conversation.draft.isEmpty, conversation.working == nil {
                    ScrollView(.horizontal) {
                        HStack(spacing: Space.xs) {
                            ForEach(Self.quick, id: \.0) { label, words in
                                Button { Task { await conversation.tellCoach(words) } } label: { Chip(label).frame(minHeight: Sizes.hitTarget) }
                                    .buttonStyle(SkinPress(.linkRow))
                            }
                        }
                        .padding(.horizontal, Space.gutter)
                    }
                    .scrollIndicators(.hidden)
                }
                InputBar(text: $conversation.draft, opens: .listening) { words, spoken in
                    Task { await conversation.send(words, spoken: spoken) }
                }
                .padding(.horizontal, Space.gutter)
            }
            .padding(.vertical, Space.s)
        }
        .ground(under: .words)
        .onAppear { opened = opened ?? journal.clock() }
        .onChange(of: conversation.unseenReply) { conversation.unseenReply = false }
    }
}
