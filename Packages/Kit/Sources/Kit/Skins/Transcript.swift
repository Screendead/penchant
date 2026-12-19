import SwiftUI

/// One line of the coach's thread, set as the theme's skin sets that role: Paper's bubble and plain lines,
/// Terminal's prompt lines, Neon's outline and glass. A style with `typedMs` types the line in the first time these
/// words are shown in this process, between 240 ms and 1 s; Reduce Motion and fixed-time renders show it at once.
public struct TranscriptLine: View {
    let words: String
    let role: TranscriptRole
    @Environment(\.look) private var look
    @Environment(\.ambientTime) private var fixed
    @State private var typedFrom: Date?

    public init(_ words: String, role: TranscriptRole) {
        self.words = words
        self.role = role
    }

    public var body: some View {
        let style = look.skin.transcript(role)
        let shape = RoundedRectangle(cornerRadius: look.corner(Radius.card))
        let text = typed(style)
        Group {
            switch style.shape {
            case .line:
                text
            case .bubble:
                text.padding(.horizontal, Space.l).padding(.vertical, Space.s).background(look.palette.surface2.color, in: shape)
            case .outline:
                text.padding(.horizontal, Space.l).padding(.vertical, Space.s)
                    .overlay(shape.strokeBorder(look.palette.accent.color, lineWidth: 1))
            case .glass:
                text.padding(.horizontal, Space.l).padding(.vertical, Space.s)
                    .background(look.palette.surface.color, in: shape)
                    .overlay(shape.strokeBorder(look.palette.line.color, lineWidth: 1))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(words)
        .onAppear {
            guard style.typedMs > 0, fixed == nil, !look.reduceMotion, TypedWords.first(words) else { return }
            typedFrom = Date()
        }
    }

    @ViewBuilder private func typed(_ style: TranscriptStyle) -> some View {
        if let typedFrom {
            let total = min(1, max(0.24, Double(words.count * style.typedMs) / 1000))
            TimelineView(.animation(minimumInterval: 1 / 30, paused: Date().timeIntervalSince(typedFrom) > total)) { context in
                let shown = min(1, context.date.timeIntervalSince(typedFrom) / total)
                // The full line stays laid out underneath, so the bubble never grows while it types.
                line(style, count: words.count).hidden()
                    .overlay(alignment: .topLeading) { line(style, count: Int(Double(words.count) * shown)) }
            }
        } else {
            line(style, count: words.count)
        }
    }

    private func line(_ style: TranscriptStyle, count: Int) -> some View {
        let prompt = Text(verbatim: style.prefix).foregroundStyle(look.palette.accent.color)
        let said = Text(verbatim: String(words.prefix(count)))
        return Text("\(prompt)\(said)").type(style.type, style.ink)
    }
}

/// Words already typed in once in this process, so a thread scrolled back or opened again shows them at once.
@MainActor enum TypedWords {
    private static var seen: Set<String> = []

    static func first(_ words: String) -> Bool { seen.insert(words).inserted }
}
