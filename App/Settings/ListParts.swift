import Kit
import SwiftUI

/// Rows that belong together on a card, under an optional heading. Every group on a page sits `RowGroup.gap` below what
/// comes before it, so a page's sections are evenly spaced whatever they hold.
struct RowGroup<Content: View>: View {
    static var gap: CGFloat { Space.xl }

    let label: String?
    let value: String?
    @ViewBuilder let content: Content

    /// `value` stands at the heading's end: a day's total.
    init(_ label: String? = nil, value: String? = nil, @ViewBuilder content: () -> Content) {
        self.label = label
        self.value = value
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let label {
                HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                    GroupLabel(label)
                    if let value { Text(value).type(TypeScale.bodyS, .muted).padding(.trailing, Space.xxs + 2) }
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
            }
            RowCard { content }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, Self.gap)
    }
}

/// A heading and a card that is not rows, spaced as a `RowGroup`.
struct CardGroup<Content: View>: View {
    let label: String?
    @ViewBuilder let content: Content

    init(_ label: String? = nil, @ViewBuilder content: () -> Content) {
        self.label = label
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let label { GroupLabel(label) }
            Pane { VStack(alignment: .leading, spacing: 0) { content } }
        }
        .padding(.top, RowGroup<EmptyView>.gap)
    }
}

/// The heading over a card.
struct GroupLabel: View {
    let words: String
    init(_ words: String) { self.words = words }

    var body: some View {
        SectionHeading(words).padding(.leading, Space.xxs + 2).padding(.bottom, Space.xs + 2)
    }
}

/// Makes one more of the list above it.
struct AddButton: View {
    let title: String
    let action: () -> Void
    @Environment(\.look) private var look
    @ScaledMetric(relativeTo: .body) private var ring = Sizes.circleButton

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.s) {
                AppIcon(.add, size: ring / 2)
                    .foregroundStyle(look.palette.text.color)
                    .frame(width: ring, height: ring)
                    .background(look.raised(look.palette.surface), in: look.dot)
                    .overlay { if !look.skin.drawsEdge(.roundButton) { look.dot.strokeBorder(look.palette.line.color, lineWidth: 1) } }
                    .skinned(.roundButton)
                Text(title).type(TypeScale.rowTitle).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: Sizes.hitTarget, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(SkinPress(.linkRow))
        .padding(.top, Space.s)
    }
}

/// A fact in a list: its title, its value at the trailing edge. Not a button.
struct ValueRow: View {
    let title: String
    let value: String?

    init(_ title: String, value: String? = nil) {
        self.title = title
        self.value = value
    }

    var body: some View {
        AdaptiveRow(spacing: Space.s) {
            Text(title).type(TypeScale.cardRow).multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if let value { Text(value).type(TypeScale.body, .muted).multilineTextAlignment(.leading) }
        }
        .padding(.vertical, Space.m)
        .frame(maxWidth: .infinity, minHeight: Sizes.cardRow, alignment: .leading)
        .rowRule()
        .accessibilityElement(children: .combine)
    }
}
