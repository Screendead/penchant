import Kit
import SwiftUI

/// Rows that belong together, after an optional small label. Every group on a page sits `RowGroup.gap` below what
/// comes before it, so a page's sections are evenly spaced whatever they hold.
struct RowGroup<Content: View>: View {
    static var gap: CGFloat { Space.xl }

    let label: String?
    @ViewBuilder let content: Content

    init(_ label: String? = nil, @ViewBuilder content: () -> Content) {
        self.label = label
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let label { GroupLabel(label) }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, Self.gap)
    }
}

/// A group's small label: what the rows under it are.
struct GroupLabel: View {
    let words: String
    init(_ words: String) { self.words = words }

    var body: some View {
        Text(words).type(TypeScale.label, .muted)
            .accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, Space.xxs)
    }
}

/// Makes one more of the list above it: a plus and the words, with no chevron and no hairline, so it never reads
/// as one of the list's own rows.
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
                    .overlay(RoundedRectangle(cornerRadius: look.corner(Radius.pill)).strokeBorder(look.palette.outline.color, lineWidth: 1))
                Text(title).type(TypeScale.rowTitle).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: Sizes.hitTarget, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(SkinPress(.quietButton))
        .padding(.top, Space.s)
    }
}

/// A fact in a list: its title, its value at the trailing edge, a hairline under it. Not a button.
struct ValueRow: View {
    let title: String
    let value: String?

    init(_ title: String, value: String? = nil) {
        self.title = title
        self.value = value
    }

    var body: some View {
        AdaptiveRow(spacing: Space.s) {
            Text(title).type(TypeScale.rowTitle).multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if let value { Text(value).type(TypeScale.body, .muted).multilineTextAlignment(.leading) }
        }
        .padding(.vertical, Space.m)
        .frame(maxWidth: .infinity, minHeight: ChoiceRow.height, alignment: .leading)
        .overlay(alignment: .bottom) { LineRule() }
        .accessibilityElement(children: .combine)
    }
}
