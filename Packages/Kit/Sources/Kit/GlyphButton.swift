import SwiftUI

/// A round button holding a drawn mark, as `RoundButton` holds a word: Settings, Back, a day on.
public struct GlyphButton<Mark: View>: View {
    let says: String
    let diameter: CGFloat
    let action: () -> Void
    let mark: Mark
    @Environment(\.look) private var look
    @Environment(\.isEnabled) private var enabled

    /// `says` is what a screen reader reads.
    public init(says: String, diameter: CGFloat = Sizes.hitTarget, action: @escaping () -> Void, @ViewBuilder mark: () -> Mark) {
        self.says = says
        self.diameter = diameter
        self.action = action
        self.mark = mark()
    }

    public var body: some View {
        let ring = look.dot
        Button(action: action) {
            mark
                .foregroundStyle(look.color(.text))
                .frame(width: diameter, height: diameter)
                .background(look.raised(look.palette.surface), in: ring)
                .overlay { if !look.skin.drawsEdge(.roundButton) { ring.strokeBorder(look.palette.line.color, lineWidth: 1) } }
                .frame(minWidth: Sizes.hitTarget, minHeight: Sizes.hitTarget)
        }
        .buttonStyle(SkinPress(.roundButton))
        .opacity(enabled ? 1 : 0.35)
        .accessibilityLabel(says)
    }
}
