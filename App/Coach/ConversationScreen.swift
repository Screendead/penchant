import Kit
import SwiftUI

/// The conversation, over the whole window: opened from a place's coach row, closed by its button or a pull down
/// on its head. The thread (or three things to try while it is empty) and the input.
struct ConversationScreen: View {
    let entry: CoachEntry
    @Environment(ConversationModel.self) private var conversation
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look
    @Environment(\.scenePhase) private var scenePhase
    @State private var pulled: CGFloat = 0
    @State private var photo: CoachPhoto?

    /// How far the head is pulled down before letting go closes the conversation.
    static let pull: CGFloat = 96

    var body: some View {
        @Bindable var conversation = conversation
        VStack(spacing: 0) {
            header
            thread
            UndoSlot(gap: Space.xs)
            AllowanceLine()
            VStack(spacing: 0) {
                if let photo {
                    AttachedPhoto(photo: photo) { self.photo = nil } send: { send(conversation.draft, spoken: false) }
                }
                HStack(alignment: .bottom, spacing: Space.xs) {
                    AttachButton(photo: $photo)
                    InputBar(text: $conversation.draft, opens: entry) { words, spoken in send(words, spoken: spoken) }
                }
                .padding(.horizontal, Space.gutter)
                .padding(.vertical, Space.s)
            }
            .changes(on: photo)
            .overlay(alignment: .top) { LineRule() }
        }
        .ground()
        .offset(y: pulled)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { navigator.closeCoach() }
        // The thread is seen whenever it is on screen with the app in front.
        .onAppear { seen() }
        .onChange(of: scenePhase) { seen() }
        .onChange(of: conversation.unseenReply) { seen() }
    }

    private func send(_ words: String, spoken: Bool) {
        let with = photo
        photo = nil
        Task { await conversation.send(words, spoken: spoken, photo: with) }
    }

    private func seen() {
        if conversation.unseenReply && scenePhase == .active { conversation.unseenReply = false }
    }

    private var header: some View {
        HStack(spacing: Space.s) {
            Button { navigator.closeCoach() } label: {
                AppIcon(.close)
                    .foregroundStyle(look.palette.text.color)
                    .frame(width: Sizes.hitTarget, height: Sizes.hitTarget, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
            .accessibilityIdentifier("coach.close")
            Spacer(minLength: 0)
            if !conversation.messages.isEmpty {
                QuietButton("Clear") { withAnimation(look.change()) { conversation.clear() } }
                    .accessibilityIdentifier("coach.clear")
            }
        }
        .frame(minHeight: Sizes.hitTarget)
        .overlay { Text("Coach").type(TypeScale.displayM).accessibilityAddTraits(.isHeader) }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal, Space.gutter)
        .padding(.top, Space.xs)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: Space.s)
                .onChanged { drag in pulled = max(0, drag.translation.height) }
                .onEnded { drag in
                    if drag.translation.height > Self.pull || drag.predictedEndTranslation.height > Self.pull * 3 {
                        navigator.closeCoach()
                    } else {
                        withAnimation(look.change()) { pulled = 0 }
                    }
                }
        )
    }

    private var thread: some View {
        GeometryReader { frame in
            ScrollViewReader { scroller in
                ScrollView {
                    VStack(alignment: .leading, spacing: Space.l) {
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
                        if let working = conversation.working { WorkingRow(turn: working).id("working") }
                    }
                    .padding(.horizontal, Space.gutter)
                    .padding(.vertical, Space.m)
                    .frame(minHeight: frame.size.height, alignment: .top)
                }
                .scrollDismissesKeyboard(.interactively)
                .defaultScrollAnchor(.bottom)
                .changes(on: conversation.messages.count)
                .onChange(of: conversation.working) {
                    if conversation.working != nil { withAnimation(look.change()) { scroller.scrollTo("working", anchor: .bottom) } }
                }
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
            VStack(alignment: .trailing, spacing: Space.xs) {
                if let photo = message.photo { PhotoThumb(photo: photo, side: 160) }
                HStack {
                    Spacer(minLength: Space.xxxl)
                    if !words.isEmpty { TranscriptLine(words, role: .person) }
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(message.spoken ? "You said: \(words)" : "You: \(words)")
                if message.waitingSince != nil {
                    if let until = message.keptUntil { KeptLine(until: until) } else { WaitingLine(message: message) }
                }
            }
        case .coach:
            VStack(alignment: .leading, spacing: Space.m) {
                ForEach(message.blocks) { BlockView(block: $0) }
                // Only a Claude reply says what it read; a phone reply has no footer.
                if let read = message.read { ReadFooter(read: read) }
                ReplyRecovery(message: message)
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

/// Under a message kept for the allowance: when it sends. Discard is on the spent card.
private struct KeptLine: View {
    let until: Date
    @Environment(JournalModel.self) private var journal

    var body: some View {
        Text("Sends at \(journal.timeWords(until))").type(TypeScale.bodyS, .muted)
    }
}

/// Three things the phone answers at once, for an empty thread. Each sends its words.
private struct TryList: View {
    @Environment(ConversationModel.self) private var conversation
    @Environment(CoachCenter.self) private var coach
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

    private var suggestions: [String] { PhoneTier.suggestions(journal, asksClaude: coach.consent.given) }
}
