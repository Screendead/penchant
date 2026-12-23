import Kit
import SwiftUI

/// Neon's drawing of each glyph. Paper's for now; the themes owner replaces this body.
@MainActor @ViewBuilder func neonIcon(_ glyph: AppGlyph, on: Bool, size: CGFloat, look: Look) -> some View {
    PaperIcon(glyph: glyph, on: on, size: size)
}
