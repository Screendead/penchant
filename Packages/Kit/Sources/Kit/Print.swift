import SwiftUI

/// The inks of a printed page. A report is black on white whatever the theme, so its page views read these and
/// never the palette.
public enum PrintInk {
    public static let paper = Color.white
    public static let ink = Color.black
    /// A day with none, a rule, a caption.
    public static let faint = Color(white: 0.55)
}

struct Printed: ViewModifier {
    let style: TypeStyle
    let ink: Color
    @Environment(\.look) private var look

    func body(content: Content) -> some View {
        content.font(look.font(style)).tracking(style.tracking).foregroundStyle(ink)
    }
}

extension View {
    /// `type` for a printed page: the style's face in a print ink, with no skin's glow.
    public func printed(_ style: TypeStyle, _ ink: Color = PrintInk.ink) -> some View {
        modifier(Printed(style: style, ink: ink))
    }
}
