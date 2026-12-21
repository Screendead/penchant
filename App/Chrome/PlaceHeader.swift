import Kit
import SwiftUI

/// The top of a place's root: what the place is at the left, Settings at the same spot on the right of every place.
/// `accessory` sits beside Settings: one quiet action, as History's Share. A place root never has a Back.
struct PlaceHeader<Leading: View, Accessory: View>: View {
    let leading: Leading
    let accessory: Accessory
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look

    init(@ViewBuilder leading: () -> Leading, @ViewBuilder accessory: () -> Accessory = { EmptyView() }) {
        self.leading = leading()
        self.accessory = accessory()
    }

    var body: some View {
        HStack(spacing: Space.s) {
            leading
            Spacer(minLength: Space.s)
            accessory
            Button { navigator.open(.settings) } label: {
                AppIcon(.settings)
                    .foregroundStyle(look.palette.text.color)
                    .frame(width: Sizes.hitTarget, height: Sizes.hitTarget, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Settings")
            .accessibilityIdentifier("place.settings")
        }
        // Like a navigation bar, the head stops growing; the page under it takes the largest sizes.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .frame(minHeight: Sizes.hitTarget)
        .padding(.horizontal, Space.gutter)
        .padding(.top, Space.xs)
    }
}

extension PlaceHeader where Leading == PlaceTitle {
    /// `detail` is a second, quieter word beside the title, as Today's date.
    init(_ title: String, detail: String? = nil, @ViewBuilder accessory: () -> Accessory = { EmptyView() }) {
        self.init(leading: { PlaceTitle(title, detail: detail) }, accessory: accessory)
    }
}

/// A place's name as its header writes it.
struct PlaceTitle: View {
    let title: String
    let detail: String?

    init(_ title: String, detail: String? = nil) {
        self.title = title
        self.detail = detail
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Space.xs) { words }
            VStack(alignment: .leading, spacing: 0) { words }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private var words: some View {
        Text(title).type(TypeScale.displayM).lineLimit(1)
        if let detail { Text(detail).type(TypeScale.body, .muted).lineLimit(1) }
    }
}
