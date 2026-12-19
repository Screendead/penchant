import Kit
import SwiftUI

/// Neon in the app: the outrun night behind, the veil over, and the tubes, dial ring, moments and transcript
/// `themes-and-design.md` section 7 lists.
struct NeonSkin: Skin {
    var ambientRates: AmbientRates { AmbientRates(backdrop: 20, veil: 0, dial: 20) }

    func backdrop(look: Look, t: TimeInterval) -> AnyView? {
        AnyView(ShaderBackdrop(shader: { ShaderLibrary.neonBackdrop($0, $1, $2) }, t: t))
    }

    func veil(look: Look, t: TimeInterval) -> AnyView? { AnyView(ThemeVeil(t: t)) }

    func transcript(_ role: TranscriptRole) -> TranscriptStyle {
        switch role {
        case .person: TranscriptStyle(shape: .outline)
        case .coach: TranscriptStyle(shape: .glass)
        case .working: TranscriptStyle(shape: .glass, ink: .muted)
        case .action: TranscriptStyle(shape: .outline, type: TypeScale.label)
        }
    }
}
