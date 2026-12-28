import Kit
import SwiftUI

/// The conversation, over the whole window: opened from a place's coach row, closed by its button or a pull down
/// on its head. The thread (or three things to try while it is empty) and the input.
struct ConversationScreen: View {
    let entry: CoachEntry
    @Environment(ConversationModel.self) private var conversation
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look
    @Environment(\.scenePhase) private var scenePhase
    @State private var pulled: CGFloat = 0
    /// Advances to put the keyboard up under words begun for the person.
    @State private var typing = 0
    /// Each message's height, and the working row's under `working`.
    @State private var heights: [String: CGFloat] = [:]
    /// The thread keeps the newest turn in place until it has settled or the person scrolls.
    @State private var following = true

    private static let working = "working"
    private static let trying = "trying"

    /// How far the head is pulled down before letting go closes the conversation.
    static let pull: CGFloat = 96

    var body: some View {
        @Bindable var conversation = conversation
        VStack(spacing: 0) {
            // Over the thread for VoiceOver, which would find a message scrolled up behind Close.
            header.zIndex(1)
            thread
            UndoSlot(gap: Space.xs)
            AllowanceLine()
            VStack(spacing: 0) {
                if conversation.draft.isEmpty, conversation.attached.isEmpty, !conversation.attaching {
                    QuickReplies { send($0, spoken: false) } fill: { words in
                        conversation.draft = words
                        typing += 1
                    }
                }
                if !conversation.attached.isEmpty || conversation.attaching { AttachedPhotos { send(conversation.draft, spoken: false) } }
                HStack(alignment: .bottom, spacing: Space.xs) {
                    AttachButton(asks: entry == .photo)
                    InputBar(text: $conversation.draft, opens: entry, focus: typing) { words, spoken in send(words, spoken: spoken) }
                }
                .padding(.horizontal, Space.gutter)
                .padding(.vertical, Space.s)
            }
            .changes(on: conversation.attached)
            .changes(on: conversation.draft.isEmpty)
            .overlay(alignment: .top) { LineRule() }
        }
        .ground(under: .words)
        .offset(y: pulled)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { navigator.closeCoach() }
        // The thread is seen whenever it is on screen with the app in front.
        .onAppear { seen() }
        .onDisappear { conversation.forgetCleared() }
        .onChange(of: scenePhase) { seen() }
        .onChange(of: conversation.unseenReply) { seen() }
    }

    private func send(_ words: String, spoken: Bool) {
        // The reply gets the whole window; Send, unlike Return, leaves the keyboard up.
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        Task { await conversation.send(words, spoken: spoken) }
    }

    private func seen() {
        if conversation.unseenReply && scenePhase == .active { conversation.unseenReply = false }
    }

    private var header: some View {
        HStack(spacing: Space.s) {
            GlyphButton(says: "Close") {
                navigator.closeCoach()
            } mark: {
                AppIcon(.close, size: Sizes.tabIcon - Space.xxs)
            }
            .accessibilityIdentifier("coach.close")
            Spacer(minLength: 0)
            if !conversation.shown.isEmpty {
                QuietButton("Clear") { withAnimation(look.change()) { conversation.clear() } }
                    .accessibilityIdentifier("coach.clear")
            } else if conversation.cleared != nil {
                QuietButton("Undo") { withAnimation(look.change()) { conversation.takeBackClear() } }
                    .accessibilityIdentifier("coach.unclear")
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
        let shown = conversation.shown
        return GeometryReader { frame in
            let room = frame.size.height - 2 * Space.m
            ScrollViewReader { scroller in
                ScrollView {
                    VStack(alignment: .leading, spacing: Space.l) {
                        if shown.isEmpty {
                            Spacer(minLength: Space.xl)
                            TryList().id(Self.trying).transition(.identity)
                        } else {
                            ForEach(shown) { message in
                                if let day = newDay(message, in: shown) { TranscriptRule(day) }
                                MessageView(message: message, last: message.id == shown.last?.id)
                                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heights[message.id] = $0 }
                                    .id(message.id)
                                    .transition(look.transition(.offset(y: Space.xl).combined(with: .opacity)))
                            }
                        }
                        if let working = conversation.working {
                            WorkingRow(turn: working)
                                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heights[Self.working] = $0 }
                                .id(Self.working)
                        } else if conversation.opening {
                            LensWorking(word: WorkingWords.waiting)
                                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heights[Self.working] = $0 }
                                .id(Self.working)
                                .transition(.identity)
                        }
                    }
                    .padding(.horizontal, Space.gutter)
                    .frame(minHeight: max(room, 0), alignment: .top)
                }
                .environment(\.inTranscript, true)
                .contentMargins(.vertical, Space.m, for: .scrollContent)
                .scrollDismissesKeyboard(.interactively)
                .defaultScrollAnchor(.bottom)
                // While a turn is followed only `settle` moves the thread: kept at its end, it would run past the
                // start of a long reply and come back.
                .defaultScrollAnchor(following ? .top : .bottom, for: .sizeChanges)
                .changes(on: shown.count)
                .onScrollPhaseChange { _, phase in if phase == .interacting { following = false } }
                .onChange(of: heights) { settle(scroller, room: room) }
                .onChange(of: room) { settle(scroller, room: room) }
                // A message or its reply came, or the coach began on one.
                .task(id: turn) {
                    following = true
                    settle(scroller, room: room)
                    try? await Task.sleep(for: .milliseconds(500))
                    guard !Task.isCancelled else { return }
                    // Once more when the arrival has come to rest: a scroll during it can stop short.
                    settle(scroller, room: room)
                    if !waiting { following = false }
                }
            }
        }
    }

    /// The day a message begins, for the first of it.
    private func newDay(_ message: CoachMessage, in shown: [CoachMessage]) -> String? {
        guard look.skin.session, let i = shown.firstIndex(where: { $0.id == message.id }) else { return nil }
        let day = journal.days.day(containing: message.at)
        guard i == 0 || journal.days.day(containing: shown[i - 1].at) != day else { return nil }
        return journal.nearDayWords(day).capitalizedFirst
    }

    private struct Turn: Equatable {
        let last: String?
        let working: String?
    }

    private var turn: Turn {
        Turn(last: conversation.shown.last?.id, working: conversation.working?.messageID ?? (conversation.opening ? Self.working : nil))
    }
    private var waiting: Bool { conversation.working != nil || conversation.opening }

    /// The newest turn, from the person's words to the end of the reply or the working row: its end at the foot of the
    /// window while it fits, else its start at the head.
    private func settle(_ scroller: ScrollViewProxy, room: CGFloat) {
        let messages = conversation.shown
        guard following else { return }
        // Cleared: the place the thread was left at is past the end of the suggestions.
        guard let last = messages.last else { return scroller.scrollTo(Self.trying, anchor: .bottom) }
        // Said unasked, the coach's own message is the turn.
        let unasked = last.from == .coach && last.answers == nil && last.answeredBy != .phone
        let from = unasked ? messages.count - 1 : messages.lastIndex { $0.from == .person } ?? messages.count - 1
        // Not laid out yet: its height calls this again.
        guard messages[from...].allSatisfy({ heights[$0.id] != nil }) else { return }
        var tall = messages[from...].reduce(CGFloat(messages.count - 1 - from) * Space.l) { $0 + (heights[$1.id] ?? 0) }
        if waiting { tall += Space.l + (heights[Self.working] ?? 0) }
        withAnimation(look.change()) {
            if tall > room, conversation.working.map({ $0.prose.isEmpty && $0.blocks.isEmpty }) != true {
                scroller.scrollTo(messages[from].id, anchor: .top)
            } else {
                scroller.scrollTo(waiting ? Self.working : last.id, anchor: .bottom)
            }
        }
    }
}

/// One message: the person's words in a bubble on the right, the coach's blocks on the left.
struct MessageView: View {
    let message: CoachMessage
    /// The small print, what it read and the way to say it missed, sits under the newest reply alone.
    let last: Bool
    @Environment(\.look) private var look

    @Environment(JournalModel.self) private var journal

    var body: some View {
        switch message.from {
        case .person:
            VStack(alignment: .trailing, spacing: Space.xs) {
                if !message.photos.isEmpty { MessagePhotos(docs: message.photos) }
                if !words.isEmpty || message.photos.isEmpty {
                    HStack {
                        if !look.skin.session { Spacer(minLength: Space.xxxl) }
                        TranscriptLine(words, role: .person, time: journal.timeWords(message.at))
                        if look.skin.session { Spacer(minLength: 0) }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(message.spoken ? "You said: \(words)" : "You: \(words)")
                }
                if message.waitingSince != nil {
                    if let until = message.keptUntil { KeptLine(until: until) } else { WaitingLine(message: message) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        case .coach:
            VStack(alignment: .leading, spacing: Space.m) {
                TranscriptHeader(who: "coach", time: journal.timeWords(message.at)).padding(.bottom, -Space.xs)
                ReplyView(blocks: standing)
                if last {
                    // Only a Claude reply says what it read; a phone reply has no footer.
                    if let read = message.read { ReadFooter(read: read) }
                    ReplyRecovery(message: message)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// A suggestion stands until something else is said, and the drawing of a week or a session until its change is taken
    /// back: both draw the plan as it is now.
    private var standing: [CoachBlock] {
        let undone = message.blocks.contains {
            if case .receipt(let words, _, _) = $0.kind { words.hasPrefix(ChangeRow.undone) } else { false }
        }
        return message.blocks.filter {
            switch $0.kind {
            case .replies: last
            case .planPreview, .sessionPreview: !undone
            default: true
            }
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

/// What a person most often wants to say, a tap away while nothing is typed (`CoachChatPage.quickReplies`). "Log a meal" begins
/// the words; the rest are sent.
private struct QuickReplies: View {
    let say: (String) -> Void
    let fill: (String) -> Void
    @Environment(JournalModel.self) private var journal

    static let training = [("Skipping today", "Skipping today."), ("Too easy", "That was too easy."), ("Too hard", "That was too hard.")]

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Space.s) {
                if journal.trainingProfile != nil {
                    ForEach(Self.training, id: \.0) { label, words in chip(label) { say(words) } }
                }
                chip("Log a meal") { fill("I ate ") }
            }
            .padding(.horizontal, Space.gutter)
        }
        .scrollIndicators(.hidden)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.top, Space.xxs)
        .accessibilityIdentifier("coach.quick")
    }

    private func chip(_ label: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Chip(label).frame(minHeight: Sizes.hitTarget).contentShape(Rectangle()) }.buttonStyle(SkinPress(.linkRow))
    }
}

/// `CoachTry`'s three, for an empty thread. Each sends its words.
private struct TryList: View {
    @Environment(ConversationModel.self) private var conversation
    @Environment(CoachCenter.self) private var coach
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            GroupLabel("Try")
            RowCard {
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
                }
                .rowPress()
            }
            }
        }
    }

    private var suggestions: [String] { CoachTry.words(journal, asksClaude: coach.consent.given) }
}
