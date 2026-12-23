import Kit
import SwiftUI

/// The app's full skins, over Kit's still ones. Widgets and the Watch never register these: no shaders there.
@MainActor enum Themes {
    static func register() {
        Skins.register(TerminalSkin(), for: .terminal)
        Skins.register(NeonSkin(), for: .neon)
    }
}

/// Neon's veil, which never moves: scanlines every 3 points and a vignette clear out to 0.55 of the half-diagonal
/// (`keep-themes.md` 5.6).
struct ThemeVeil: View {
    var body: some View {
        // ShaderLibrary is looked up by name: an argument list that differs from Veil.metal's compiles and draws nothing.
        ShaderFill(t: 0) { size, _, _ in ShaderLibrary.themeVeil(size, .float(3), .float(0.07), .float(0.55), .float(0.22)) }
    }
}

/// A full-window fill by one of the theme shaders, handed the size, the display scale and the time.
struct ShaderFill: View {
    let t: TimeInterval
    let shader: (Shader.Argument, Shader.Argument, Shader.Argument) -> Shader
    @Environment(\.displayScale) private var scale

    /// A shader's floats hold 24 bits, so seconds since 2001 would step a minute at a time. Every loop in the shaders
    /// (1.6 s, 7 s, 1/2.3 s) closes on this many seconds.
    static let period: TimeInterval = 1400

    var body: some View {
        GeometryReader { geo in
            Rectangle().fill(
                shader(.float2(geo.size), .float(scale), .float(t.truncatingRemainder(dividingBy: Self.period))))
        }
    }
}
