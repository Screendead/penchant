import Kit
import SwiftUI

/// The app's full skins, over Kit's still ones. Widgets and the Watch never register these: no shaders there.
@MainActor enum Themes {
    static func register() {
        Skins.register(TerminalSkin(), for: .terminal)
        Skins.register(NeonSkin(), for: .neon)
    }
}

/// The veil both dark themes share: scanlines at `pitch` points and up to `lines` alpha, a vignette clear out to
/// `vignetteStart` of the half-diagonal and reaching `vignetteAlpha` at the corners, with Terminal's refresh band
/// when `band` is set. One full-window fragment pass. The defaults draw the veil as it was before it took strengths.
struct ThemeVeil: View {
    let t: TimeInterval
    var pitch: CGFloat = 3
    var band = false
    var lines: Double = 0.18
    var vignetteStart: Double = 0
    var vignetteAlpha: Double = 0.45
    @Environment(\.displayScale) private var scale

    var body: some View {
        GeometryReader { geo in
            // ShaderLibrary is looked up by name: an argument list that differs from Veil.metal's compiles and draws nothing.
            Rectangle().fill(
                ShaderLibrary.themeVeil(
                    .float2(geo.size), .float(scale), .float(t), .float(pitch), .float(band ? 1 : 0), .float(lines),
                    .float(vignetteStart), .float(vignetteAlpha)))
        }
    }
}

/// What a skin may draw for one of the bar's places instead of its name, such as Terminal's tmux windows. The bar
/// keeps the button, its hit target, its selected trait and its identifier; the skin draws only the label.
@MainActor protocol PlaceLabelSkin {
    /// `index` counts from 0 in the bar's order; `name` is the place's word as the bar writes it.
    func placeLabel(_ name: String, index: Int, here: Bool, look: Look) -> AnyView?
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
