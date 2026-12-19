import Kit
import SwiftUI

/// "Type or say it": the conversation's input. Typing edits `text`; the microphone listens through
/// `@Environment(\.dictation)` and writes what it hears into `text`; `send` gets the words and whether they were
/// said. Heard words wait in the field until the person sends them.
struct InputBar: View {
    @Binding var text: String
    let send: (_ words: String, _ spoken: Bool) -> Void

    @Environment(\.dictation) private var dictation
    @Environment(\.look) private var look
    @State private var listening = false
    @State private var spoken = false
    @State private var trouble: String?
    @State private var listen: Task<Void, Never>?

    private var words: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            if let trouble {
                Text(trouble).type(TypeScale.bodyS, .muted).transition(look.transition(.opacity))
            }
            HStack(spacing: Space.s) {
                field
                if !words.isEmpty && !listening {
                    round("arrow.up", says: "Send", filled: true, action: submit)
                } else if dictation.available(for: .current) {
                    round(
                        listening ? "stop.fill" : "mic", says: listening ? "Stop listening" : "Say it",
                        filled: listening, action: toggleListening)
                }
            }
        }
        .changes(on: listening)
        .changes(on: trouble)
        .onChange(of: text) { if words.isEmpty && !listening { spoken = false } }
        .onDisappear {
            listen?.cancel()
            Task { await dictation.stop() }
        }
    }

    private var field: some View {
        let shape = RoundedRectangle(cornerRadius: look.corner(Radius.input))
        return TextField(listening ? "Listening" : "Ask or tell your coach", text: $text)
            .font(look.font(TypeScale.bodyL))
            .submitLabel(.send)
            .onSubmit(submit)
            .padding(.horizontal, Space.l)
            .padding(.vertical, Space.xs)
            .frame(minHeight: Sizes.pillHeight)
            .background(look.palette.surface.color, in: shape)
            .overlay(shape.strokeBorder(listening ? look.palette.accent.color : look.palette.outline.color, lineWidth: 1.5))
            .accessibilityIdentifier("coach.input")
    }

    private func round(_ symbol: String, says: String, filled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(filled ? look.palette.onAccent.color : look.palette.text.color)
                .frame(width: Sizes.pillHeight, height: Sizes.pillHeight)
                .background(filled ? look.palette.accent.color : look.palette.surface.color, in: Circle())
                .overlay(Circle().strokeBorder(filled ? .clear : look.palette.outline.color, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(says)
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
