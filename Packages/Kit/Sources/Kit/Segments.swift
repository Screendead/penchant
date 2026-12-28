import SwiftUI

/// A few short choices side by side, one of them on: a chart's range, its bar, its measure. The one on is filled
/// with the accent and slides to the next choice. Past the width of one row, as at the
/// accessibility sizes, the choices stack.
public struct Segments<Value: Hashable>: View {
    public struct Option {
        let value: Value
        let title: String
        let spoken: String

        public init(_ value: Value, _ title: String, spoken: String? = nil) {
            self.value = value
            self.title = title
            self.spoken = spoken ?? title
        }
    }

    let options: [Option]
    let selected: Value
    let label: String
    let choose: (Value) -> Void
    @Environment(\.look) private var look
    @Namespace private var fill

    /// `label` names the choice for VoiceOver: "Range".
    public init(_ label: String, _ options: [Option], selected: Value, choose: @escaping (Value) -> Void) {
        self.label = label
        self.options = options
        self.selected = selected
        self.choose = choose
    }

    public var body: some View {
        ViewThatFits(in: .horizontal) {
            track(Radius.pill) { HStack(spacing: 0) { buttons(Radius.pill, fixed: true) } }
            track(Radius.tile) { VStack(spacing: 0) { buttons(Radius.tile - Self.inset, fixed: false) } }
        }
        .animation(look.change(milliseconds: Durations.placeSwitch), value: selected)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private func track(_ radius: CGFloat, @ViewBuilder _ content: () -> some View) -> some View {
        content()
            .padding(Self.inset)
            .background(look.raised(look.palette.surface), in: shape(radius))
            .overlay { shape(radius).strokeBorder(look.palette.line.color, lineWidth: 1) }
    }

    @ViewBuilder private func buttons(_ radius: CGFloat, fixed: Bool) -> some View {
        ForEach(options, id: \.value) { option in
            let on = option.value == selected
            Button {
                if !on { choose(option.value) }
            } label: {
                Text(option.title)
                    .buttonWords(on ? .onAccent : .muted)
                    .lineLimit(1)
                    .fixedSize(horizontal: fixed, vertical: false)
                    .padding(.horizontal, Space.s)
                    .frame(maxWidth: .infinity, minHeight: Sizes.hitTarget - 2 * Self.inset)
                    .background {
                        if on {
                            shape(radius).fill(look.palette.accent.color)
                                .skinned(.segmentOn)
                                .matchedGeometryEffect(id: "on", in: fill)
                        }
                    }
                    .contentShape(Rectangle())
            }
            .buttonStyle(SkinPress(.segment))
            .accessibilityLabel(option.spoken)
            .accessibilityAddTraits(on ? .isSelected : [])
        }
    }

    private func shape(_ radius: CGFloat) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: look.corner(radius))
    }

    static var inset: CGFloat { 3 }
}
