import SwiftUI

/// A few short choices side by side, one of them on: a chart's range, its bar, its measure. The one on is filled
/// with the accent and slides to the next choice. Skins dress it as a chip. Past the width of one row, as at the
/// accessibility sizes, the choices stack.
public struct Segments<Value: Hashable>: View {
    public struct Option {
        let value: Value
        let title: String

        public init(_ value: Value, _ title: String) {
            self.value = value
            self.title = title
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
            HStack(spacing: 0) { buttons(fixed: true) }
            VStack(spacing: 0) { buttons(fixed: false) }
        }
        .padding(Self.inset)
        .background(look.palette.surface.color, in: shape(Radius.tile))
        .overlay { if !look.skin.drawsEdge(.chip) { shape(Radius.tile).strokeBorder(look.palette.line.color, lineWidth: 1.5) } }
        .skinned(.chip)
        .animation(look.change(milliseconds: Durations.placeSwitch), value: selected)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    @ViewBuilder private func buttons(fixed: Bool) -> some View {
        ForEach(options, id: \.value) { option in
            let on = option.value == selected
            Button {
                if !on { choose(option.value) }
            } label: {
                Text(option.title)
                    .type(TypeScale.label, on ? .onAccent : .muted)
                    .textCase(look.faces.upperCaseLabels ? .uppercase : nil)
                    .lineLimit(1)
                    .fixedSize(horizontal: fixed, vertical: false)
                    .padding(.horizontal, Space.s)
                    .frame(maxWidth: .infinity, minHeight: Sizes.hitTarget - 2 * Self.inset)
                    .background {
                        if on {
                            shape(Radius.tile - Self.inset).fill(look.palette.accent.color)
                                .matchedGeometryEffect(id: "on", in: fill)
                        }
                    }
                    .contentShape(Rectangle())
            }
            .buttonStyle(SkinPress(.linkRow))
            .accessibilityAddTraits(on ? .isSelected : [])
        }
    }

    private func shape(_ radius: CGFloat) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: look.corner(radius))
    }

    static var inset: CGFloat { 3 }
}
