import Kit
import SwiftUI

/// Terminal's drawing of each glyph. Paper's for now; the themes owner replaces this body.
@MainActor @ViewBuilder func terminalIcon(_ glyph: AppGlyph, on: Bool, size: CGFloat, look: Look) -> some View {
    PaperIcon(glyph: glyph, on: on, size: size)
}
