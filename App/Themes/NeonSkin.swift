import Kit
import SwiftUI

/// Neon in the app: the outrun night behind, the veil over, and the tubes, dial ring, moments and transcript
/// `themes-and-design.md` section 7 lists.
struct NeonSkin: Skin {
    var ambientRates: AmbientRates { AmbientRates(backdrop: 20, veil: 0, dial: 15) }

    func chrome(_ part: SkinPart, pressed: Bool, look: Look, t: TimeInterval) -> AnyView? {
        NeonParts.chrome(part, pressed: pressed, look: look, t: t, glow: .blurred)
    }

    func backdrop(look: Look, t: TimeInterval) -> AnyView? {
        AnyView(ShaderBackdrop(shader: { ShaderLibrary.neonBackdrop($0, $1, $2) }, t: look.reduceMotion ? 0 : t))
    }

    func veil(look: Look, t: TimeInterval) -> AnyView? { AnyView(ThemeVeil(t: 0, pitch: 3)) }

    func dialFace(look: Look, t: TimeInterval, diameter: CGFloat, beads: [SkinBead]) -> AnyView? {
        let comet = look.reduceMotion ? 0 : t.truncatingRemainder(dividingBy: 6) / 6 * 2 * .pi
        return AnyView(NeonRing(diameter: diameter, comet: comet, glow: .blurred))
    }

    func moment(_ moment: SkinMoment, look: Look, progress: Double) -> AnyView? {
        switch moment {
        case .themeChosen: AnyView(NeonSign(progress: progress))
        case .launch: AnyView(NeonStrikeOn(progress: progress))
        case .entrySaved: nil
        }
    }

    func transcript(_ role: TranscriptRole) -> TranscriptStyle { NeonParts.transcript(role) }
}

/// Theme chosen (3.0 s): dark in 0.27 s, `NEON` strikes letter by letter in pink and cyan, an underline, then the
/// screen comes back in six bands from the top.
struct NeonSign: View {
    let progress: Double

    var body: some View {
        GeometryReader { geo in
            let p = progress
            let dark = min(1, p / 0.09)
            let size = min(0.2 * geo.size.width, 120)
            ZStack {
                VStack(spacing: 0) {
                    ForEach(0..<6, id: \.self) { band in
                        Color.black.opacity(dark * (1 - Self.strike(p, from: 0.72 + Double(band) * 0.04, span: 0.06)))
                    }
                }
                VStack(spacing: size * 0.12) {
                    HStack(spacing: size * 0.06) {
                        ForEach(Array("NEON".enumerated()), id: \.offset) { i, letter in
                            let power = Self.strike(p, from: 0.12 + Double(i) * 0.08, span: 0.08)
                            let ink = i % 2 == 0 ? NeonInk.pink.color : NeonInk.cyan.color
                            Text(String(letter))
                                .font(.custom(Faces.display, size: size).weight(.heavy))
                                .foregroundStyle(ink.opacity(0.15 + 0.85 * power))
                                .shadow(color: ink.opacity(0.8 * power), radius: 5)
                                .shadow(color: ink.opacity(0.45 * power), radius: 14)
                        }
                    }
                    Capsule().fill(NeonInk.pink.color)
                        .frame(width: size * 3.2 * Self.strike(p, from: 0.46, span: 0.1), height: 2.6)
                        .shadow(color: NeonInk.pink.color.opacity(0.8), radius: 6)
                }
                .opacity(dark * (1 - Self.strike(p, from: 0.66, span: 0.08)))
                .position(x: geo.size.width / 2, y: geo.size.height / 2)
            }
        }
    }

    /// A sign striking on: 0 before `from`, then 0.7, 0.05, 0.9, 0.15 in turn over `span`, then 1.
    static func strike(_ p: Double, from: Double, span: Double) -> Double {
        guard p >= from else { return 0 }
        let k = (p - from) / span
        guard k < 1 else { return 1 }
        return [0.7, 0.05, 0.9, 0.15, 1][min(4, Int(k * 5))]
    }
}

/// Launch (2.2 s): black, then the app stutters on like a sign between 68% and 94%.
struct NeonStrikeOn: View {
    let progress: Double

    var body: some View { Color.black.opacity(1 - NeonSign.strike(progress, from: 0.68, span: 0.26)) }
}
