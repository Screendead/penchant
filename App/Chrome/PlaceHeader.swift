import Kit
import SwiftUI

/// The top of a place's root: what the place is at the left, Settings at the same spot on the right of every place.
/// `accessory` sits beside Settings: one quiet action, as History's Share. A place root never has a Back.
struct PlaceHeader<Leading: View, Accessory: View>: View {
    let leading: Leading
    let accessory: Accessory
    @Environment(Navigator.self) private var navigator

    init(@ViewBuilder leading: () -> Leading, @ViewBuilder accessory: () -> Accessory = { EmptyView() }) {
        self.leading = leading()
        self.accessory = accessory()
    }

    var body: some View {
        HStack(spacing: Space.s) {
            leading
            Spacer(minLength: Space.s)
            accessory
            GlyphButton(says: "Settings") {
                navigator.open(.settings)
            } mark: {
                AppIcon(.settings, size: Sizes.tabIcon - 2)
            }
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
        self.init(leading: { PlaceTitle(title, detail: detail, style: TypeScale.displayXL) }, accessory: accessory)
    }
}

/// A place's name as its header writes it: at the size of every page's title, or `displayM` beside a day's arrows.
struct PlaceTitle: View {
    let title: String
    let detail: String?
    let style: TypeStyle

    init(_ title: String, detail: String? = nil, style: TypeStyle = TypeScale.displayM) {
        self.title = title
        self.detail = detail
        self.style = style
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            // A hair of slack: offered back the width it had just asked for, less a rounding error, it broke in two.
            HStack(alignment: .firstTextBaseline, spacing: Space.xs) { words }.padding(.trailing, -0.01)
            VStack(alignment: .leading, spacing: 0) { words }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private var words: some View {
        Text(title).type(style).lineLimit(1)
        if let detail { Text(detail).type(TypeScale.body, .muted).lineLimit(1) }
    }
}
