import SwiftUI

/// The inks of a printed page. A report is black on white whatever the theme, so its page views read these and
/// never the palette.
public enum PrintInk {
    public static let paper = Color.white
    public static let ink = Color.black
    /// A day with none, a rule, a caption.
    public static let faint = Color(white: 0.55)
}
