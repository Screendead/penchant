import Kit
import SwiftUI

/// Terminal in the app: the glyph rain behind, the glass over, and the chrome, dial face, moments and transcript
/// `themes-and-design.md` section 7 lists.
struct TerminalSkin: Skin {
    var ambientRates: AmbientRates { AmbientRates(backdrop: 15, veil: 15, dial: 15) }

    func backdrop(look: Look, t: TimeInterval) -> AnyView? {
        AnyView(ShaderBackdrop(shader: { ShaderLibrary.terminalBackdrop($0, $1, $2) }, t: t))
    }

    func veil(look: Look, t: TimeInterval) -> AnyView? { AnyView(ThemeVeil(t: t, band: true)) }

    func transcript(_ role: TranscriptRole) -> TranscriptStyle {
        switch role {
        case .person: TranscriptStyle(shape: .line, type: TypeScale.monoM, prefix: "> ")
        case .coach: TranscriptStyle(shape: .line, type: TypeScale.monoM, typedMs: 6)
        case .working: TranscriptStyle(shape: .line, type: TypeScale.monoM, ink: .muted)
        case .action: TranscriptStyle(shape: .outline, type: TypeScale.monoM)
        }
    }
}
