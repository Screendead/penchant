import Kit
import SwiftUI

/// The app's full skins, over Kit's still ones. Widgets and the Watch never register these: no shaders there.
@MainActor enum Themes {
    static func register() {
        Skins.register(TerminalSkin(), for: .terminal)
        Skins.register(NeonSkin(), for: .neon)
    }
}

/// The veil both dark themes share: scanlines at `pitch` points and a vignette, with Terminal's refresh band when
/// `band` is 1. One full-window fragment pass.
struct ThemeVeil: View {
    let t: TimeInterval
    var pitch: CGFloat = 3
    var band = false
    @Environment(\.displayScale) private var scale

    var body: some View {
        GeometryReader { geo in
            Rectangle().fill(
                ShaderLibrary.themeVeil(
                    .float2(geo.size), .float(scale), .float(t), .float(pitch), .float(band ? 1 : 0)))
        }
    }
}

/// A full-window backdrop drawn by one of the theme shaders, each `(size, scale, t)`.
struct ShaderBackdrop: View {
    let shader: (Shader.Argument, Shader.Argument, Shader.Argument) -> Shader
    let t: TimeInterval
    @Environment(\.displayScale) private var scale

    var body: some View {
        GeometryReader { geo in
            Rectangle().fill(shader(.float2(geo.size), .float(scale), .float(t)))
        }
    }
}
