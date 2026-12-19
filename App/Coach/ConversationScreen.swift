import Kit
import SwiftUI

/// The conversation: the place the app opens in when nothing is needed. Today's Needs card at the top, the thread
/// under it (or three things to try while it is empty), and the input bar above the app bar.
struct ConversationScreen: View {
    @Environment(ConversationModel.self) private var conversation
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    var body: some View {
        @Bindable var conversation = conversation
        VStack(spacing: 0) {
            header
            thread
            InputBar(text: $conversation.draft) { words, spoken in
                Task { await conversation.send(words, spoken: spoken) }
            }
            .padding(.horizontal, Space.gutter)
            .padding(.vertical, Space.s)
            .overlay(alignment: .top) { LineRule() }
        }
        .background(look.palette.bg.color.ignoresSafeArea())
    }

    private var header: some View {
        Text("Coach")
            .type(TypeScale.body, .muted)
            .frame(maxWidth: .infinity, minHeight: Sizes.hitTarget)
            .accessibilityAddTraits(.isHeader)
            .overlay(alignment: .trailing) {
                if !conversation.messages.isEmpty {
                    QuietButton("Clear") { withAnimation(look.change()) { conversation.clear() } }
                        .padding(.trailing, Space.gutter - Space.s)
                        .accessibilityIdentifier("coach.clear")
                }
            }
    }

    private var thread: some View {
        GeometryReader { frame in
            ScrollViewReader { scroller in
                ScrollView {
                    VStack(alignment: .leading, spacing: Space.l) {
                        if !journal.walkThrough.isEmpty { NeedsCard() }
                        if conversation.messages.isEmpty {
                            Spacer(minLength: Space.xl)
                            TryList().transition(.identity)
                        } else {
                            ForEach(conversation.messages) { message in
                                MessageView(message: message)
                                    .id(message.id)
                                    .transition(look.transition(.move(edge: .bottom).combined(with: .opacity)))
                            }
                        }
                    }
                    .padding(.horizontal, Space.gutter)
                    .padding(.vertical, Space.m)
                    .frame(minHeight: frame.size.height, alignment: .top)
                }
                .scrollDismissesKeyboard(.interactively)
                .defaultScrollAnchor(.bottom)
                .changes(on: conversation.messages.count)
                .onChange(of: conversation.messages.last?.blocks) {
                    guard let last = conversation.messages.last?.id else { return }
                    withAnimation(look.change()) { scroller.scrollTo(last, anchor: .bottom) }
                }
            }
        }
    }
}

/// One message: the person's words in a bubble on the right, the coach's blocks on the left.
private struct MessageView: View {
    let message: CoachMessage
    @Environment(\.look) private var look

    var body: some View {
        switch message.from {
        case .person:
            HStack {
                Spacer(minLength: Space.xxxl)
                Text(words)
                    .type(TypeScale.bodyL)
                    .padding(.horizontal, Space.l)
                    .padding(.vertical, Space.s)
                    .background(look.palette.surface2.color, in: RoundedRectangle(cornerRadius: look.corner(Radius.card)))
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(message.spoken ? "You said: \(words)" : "You: \(words)")
        case .coach:
            VStack(alignment: .leading, spacing: Space.m) {
                ForEach(message.blocks) { BlockView(block: $0) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var words: String {
        message.blocks.compactMap { block -> String? in
            if case .text(let words) = block.kind { return words }
            return nil
        }
        .joined(separator: "\n")
    }
}

/// Three things the phone answers at once, for an empty thread. Each sends its words.
private struct TryList: View {
    @Environment(ConversationModel.self) private var conversation
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("TRY").type(TrainType.eyebrow, .muted).padding(.bottom, Space.xs)
            ForEach(suggestions, id: \.self) { words in
                Button {
                    Task { await conversation.send(words) }
                } label: {
                    HStack(spacing: Space.s) {
                        Text(words).type(TypeScale.bodyL).multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(look.palette.muted.color)
                            .accessibilityHidden(true)
                    }
                    .padding(.vertical, Space.m)
                    .frame(maxWidth: .infinity, minHeight: ChoiceRow.height, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .overlay(alignment: .bottom) { LineRule() }
            }
        }
    }

    private var suggestions: [String] {
        guard let habit = journal.activeHabits.first else { return ["what can you do?", "turn off check-ins"] }
        return [
            "had \(journal.amountWords(1, of: habit)) of \(habit.name.lowercased())", "what's next today?",
            "turn off check-ins",
        ]
    }
}

struct LineRule: View {
    @Environment(\.look) private var look
    var body: some View { look.palette.line.color.frame(height: 1) }
}
