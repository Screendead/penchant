import Kit
import SwiftUI

/// "Type or say it": the conversation's input. Typing edits `text`; the microphone listens through
/// `@Environment(\.dictation)` and writes what it hears into `text`; `send` gets the words and whether they were
/// said. Heard words wait in the field until the person sends them.
struct InputBar: View {
    @Binding var text: String
    /// How it starts: `.typing` with the keyboard up, `.listening` with the microphone on.
    var opens: CoachEntry = .reading
    /// Each advance puts the keyboard up.
    var focus = 0
    let send: (_ words: String, _ spoken: Bool) -> Void

    @Environment(\.dictation) private var dictation
    @Environment(\.look) private var look
    @State private var listening = false
    @State private var spoken = false
    @State private var trouble: String?
    @State private var listen: Task<Void, Never>?
    @FocusState private var typing: Bool

    private var words: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            if let trouble {
                Text(trouble).type(TypeScale.bodyS, .muted).transition(look.transition(.opacity))
            }
            HStack(alignment: .bottom, spacing: Space.s) {
                field
                if !words.isEmpty && !listening {
                    if look.skin.session {
                        QuietButton("Send", action: submit).environment(\.inTranscript, true)
                    } else {
                        round(says: "Send", filled: true, action: submit) { AppIcon(.send) }
                    }
                } else if dictation.available(for: .current) {
                    round(says: listening ? "Stop listening" : "Say it", filled: listening, action: toggleListening) {
                        if listening {
                            RoundedRectangle(cornerRadius: look.corner(Space.xxs)).frame(width: Space.m, height: Space.m)
                        } else {
                            AppIcon(.mic)
                        }
                    }
                }
            }
        }
        .changes(on: listening)
        .changes(on: trouble)
        .onChange(of: text) { if words.isEmpty && !listening { spoken = false } }
        .onChange(of: focus) { typing = true }
        .onAppear {
            switch opens {
            case .reading, .photo: break
            case .typing: typing = true
            case .listening: if dictation.available(for: .current) { startListening() } else { typing = true }
            }
        }
        .onDisappear {
            listen?.cancel()
            Task { await dictation.stop() }
        }
    }

    private var field: some View {
        let shape = FieldShape(look)
        // A session's prompt stands in front of the first line.
        return HStack(alignment: .top, spacing: Space.s) {
            if look.skin.session { Text("$").type(TypeScale.bodyL.weighing(700), .accent).accessibilityHidden(true) }
            TextField(
                "Ask or tell your coach", text: typed, prompt: Text(listening ? "Listening" : "Ask or tell your coach").foregroundStyle(look.palette.muted.color), axis: .vertical
            )
            .lineLimit(1...5)
            .font(look.font(TypeScale.bodyL))
            .focused($typing)
            .submitLabel(.send)
            .onSubmit(submit)
            .accessibilityIdentifier("coach.input")
        }
            .padding(.horizontal, look.skin.session ? 0 : Space.l)
            .padding(.vertical, Space.xs)
            .frame(minHeight: Sizes.pillHeight)
            .fieldGround(look.skin.session ? .clear : look.palette.surface.color, in: shape)
            .overlay {
                if !look.skin.drawsEdge(.field) {
                    shape.strokeBorder(listening ? look.palette.accent.color : look.palette.outline.color, lineWidth: 1.5)
                } else if !look.skin.session {
                    Color.clear.skinned(.field)
                }
            }
    }

    private func round<Mark: View>(
        says: String, filled: Bool, action: @escaping () -> Void, @ViewBuilder mark: () -> Mark
    ) -> some View {
        Button(action: action) {
            mark()
                .foregroundStyle(filled ? look.palette.onAccent.color : look.palette.text.color)
                .frame(width: Sizes.pillHeight, height: Sizes.pillHeight)
                .background(filled ? look.palette.accent.color : look.palette.surface.color, in: look.dot)
                .overlay { if !look.skin.drawsEdge(.roundButton) { look.dot.strokeBorder(filled ? .clear : look.palette.outline.color, lineWidth: 1.5) } }
        }
        .buttonStyle(SkinPress(.roundButton))
        .accessibilityLabel(says)
    }

    /// A field that grows can take Return as a new line instead of submitting; here it always sends.
    private var typed: Binding<String> {
        Binding(get: { text }, set: { new in
            guard new.count == text.count + 1, new.last == "\n", new.dropLast() == text else { return text = new }
            submit()
        })
    }

    private func submit() {
        guard !words.isEmpty else { return }
        if listening { stopListening() }
        send(words, spoken)
        spoken = false
    }

    private func toggleListening() {
        if listening { stopListening() } else { startListening() }
    }

    private func startListening() {
        trouble = nil
        listening = true
        let before = words
        listen = Task {
            for await event in dictation.listen(locale: .current) {
                switch event {
                case .heard(let heard), .finished(let heard):
                    guard !heard.isEmpty else { continue }
                    text = before.isEmpty ? heard : before + " " + heard
                    spoken = true
                case .failed(let failure):
                    trouble = Self.words(for: failure)
                }
            }
            listening = false
        }
    }

    private func stopListening() {
        Task { await dictation.stop() }
    }

    private static func words(for failure: DictationFailure) -> String {
        switch failure {
        case .denied: "Speech is off for Penchant. Turn on Microphone and Speech Recognition in Settings."
        case .unavailable: "Speech isn't working on this iPhone right now. Type it instead."
        case .nothingHeard: "Nothing heard. Try again."
        }
    }
}
