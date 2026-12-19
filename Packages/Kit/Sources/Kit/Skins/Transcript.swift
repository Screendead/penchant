import SwiftUI

/// One line of the coach's thread, set as the theme's skin sets that role: Paper's bubble and plain lines,
/// Terminal's prompt lines, Neon's outline and glass.
public struct TranscriptLine: View {
    let words: String
    let role: TranscriptRole
    @Environment(\.look) private var look

    public init(_ words: String, role: TranscriptRole) {
        self.words = words
        self.role = role
    }

    public var body: some View {
        let style = look.skin.transcript(role)
        let shape = RoundedRectangle(cornerRadius: look.corner(Radius.card))
        let text = Text(style.prefix + words).type(style.type, style.ink)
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
}
