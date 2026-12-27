import SwiftUI

/// What the things under it are: small muted words, or the theme's own setting of them.
public struct SectionHeading: View {
    let words: String
    @Environment(\.look) private var look
    @Environment(\.dynamicTypeSize) private var size

    public init(_ words: String) { self.words = words }

    public var body: some View {
        Group {
            if let own = look.skin.heading(words, closes: size <= .xxLarge) {
                own.font(look.font(TypeScale.section))
            } else {
                Text(words).type(TypeScale.section, .muted)
                    .modifier(SkinGlow(glow: look.skin.headingGlow(TypeScale.section, look: look)))
            }
        }
        .accessibilityLabel(words)
        .accessibilityAddTraits(.isHeader)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The short context line over a page's title, in capitals or in the theme's own setting of a heading.
struct Eyebrow: View {
    let words: String
    @Environment(\.look) private var look

    var body: some View {
        if let own = look.skin.heading(words, closes: true) {
            own.font(look.font(TypeScale.section)).accessibilityLabel(words)
        } else {
            Text(words).type(TrainType.eyebrow, .muted).textCase(.uppercase)
        }
    }
}

extension EnvironmentValues {
    /// How far a card holds its rows in from its edges; 0 for a row on the page itself, which draws its own hairline.
    @Entry var rowInset: CGFloat = 0
}

/// Rows on one card, a hairline between them. Any view in it is a row.
public struct RowCard<Content: View>: View {
    let content: Content
    @Environment(\.look) private var look

    public init(@ViewBuilder content: () -> Content) { self.content = content() }

    static var inset: CGFloat { Space.l }

    public var body: some View {
        // On the rows themselves: they keep the environment they were made in, not the card's.
        Group(subviews: content.environment(\.rowInset, Self.inset)) { rows in
            if !rows.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(rows) { row in
                        if row.id != rows.first?.id {
                            look.palette.line.color.frame(height: 1).padding(.leading, Self.inset)
                        }
                        row.padding(.horizontal, Self.inset)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card(.pane)
            }
        }
    }
}

struct RowRule: ViewModifier {
    @Environment(\.rowInset) private var inset
    @Environment(\.look) private var look

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) { if inset == 0 { look.palette.line.color.frame(height: 1) } }
    }
}

/// A row that answers a press right to its card's edges.
struct RowPress: ViewModifier {
    let part: SkinPart
    @Environment(\.rowInset) private var inset

    func body(content: Content) -> some View {
        content.buttonStyle(RowStyle(part: part, inset: inset)).padding(.horizontal, -inset)
    }
}

private struct RowStyle: ButtonStyle {
    let part: SkinPart
    let inset: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        SkinPressBody(
            part: part, label: configuration.label.padding(.horizontal, inset).contentShape(Rectangle()),
            pressed: configuration.isPressed)
    }
}

extension View {
    /// A row's hairline, which its card draws instead when it stands on one.
    public func rowRule() -> some View { modifier(RowRule()) }

    /// A button that is a row: it answers a press in the theme, out to the edges of its card.
    public func rowPress(_ part: SkinPart = .linkRow) -> some View { modifier(RowPress(part: part)) }

    /// The raised pill a header's words stand in: the date.
    public func pillGround() -> some View { modifier(PillGround()) }
}

struct PillGround: ViewModifier {
    @Environment(\.look) private var look

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: look.corner(Radius.pill))
        content
            .background(look.raised(look.palette.surface), in: shape)
            .overlay(shape.strokeBorder(look.palette.line.color, lineWidth: 1))
            .contentShape(shape)
    }
}
