import Kit
import SwiftUI

/// Neon in the app: the outrun night behind, the veil over, and the tubes, dial ring, moments and transcript
/// `themes-and-design.md` section 7 lists.
struct NeonSkin: Skin {
    var ambientRates: AmbientRates { AmbientRates(backdrop: 20, veil: 0, dial: 15) }

    func chrome(_ part: SkinPart, pressed: Bool, look: Look) -> AnyView? {
        NeonParts.chrome(part, pressed: pressed, look: look, glow: .blurred)
    }

    func chromeRate(_ part: SkinPart) -> Double { part == .logButton || part == .place ? 15 : 0 }

    func chromeMotion(_ part: SkinPart, look: Look, t: TimeInterval) -> AnyView? {
        guard !look.reduceMotion else { return nil }
        if part == .logButton { return AnyView(NeonGlint(t: t)) }
        return look.dimFlashingLights ? nil : AnyView(NeonStutter(t: t))
    }

    func drawsEdge(_ part: SkinPart) -> Bool { NeonParts.drawsEdge(part) }

    func card(_ card: SkinCard, look: Look) -> AnyView? { NeonParts.card(card, look: look, glow: .blurred) }

    func tallCard(_ card: SkinCard, look: Look) -> AnyView? { NeonParts.tallCard(card, look: look) }

    var drawsCardEdge: Bool { true }

    func backdrop(look: Look, t: TimeInterval, under: SkinGroundKind) -> AnyView? {
        AnyView(NeonNight(t: look.reduceMotion ? 0 : t, sun: under == .cards ? NeonNight.sunBehindCards : NeonGround.ceiling))
    }

    /// A section's heading stands on the sky itself, and scrolls over the sun.
    func headingGlow(_ style: TypeStyle, look: Look) -> [SkinShadow] {
        guard style == TypeScale.section else { return [] }
        return [SkinShadow(look.palette.bg.color, radius: 2), SkinShadow(look.palette.bg.color, radius: 4), SkinShadow(look.palette.bg.color.opacity(0.9), radius: 9)]
    }

    func veil(look: Look, t: TimeInterval) -> AnyView? { AnyView(ThemeVeil()) }

    func dialRest(look: Look, diameter: CGFloat) -> AnyView? { AnyView(NeonRing(diameter: diameter, glow: .blurred)) }

    func dialFace(look: Look, t: TimeInterval, diameter: CGFloat, beads: [SkinBead]) -> AnyView? {
        AnyView(NeonComet(diameter: diameter, angle: look.reduceMotion ? 0 : t.truncatingRemainder(dividingBy: 6) / 6 * 2 * .pi))
    }

    func momentSpan(_ moment: SkinMoment) -> TimeInterval {
        switch moment {
        case .launch: 2.2
        case .themeChosen: 3
        case .entrySaved: 0.95
        }
    }

    func moment(_ moment: SkinMoment, look: Look, progress: Double, anchors: SkinAnchors, leaving: Image?) -> AnyView? {
        switch moment {
        case .themeChosen: return AnyView(NeonSign(progress: progress, leaving: leaving))
        case .launch: return AnyView(NeonSunrise(progress: progress, dim: look.dimFlashingLights))
        case .entrySaved:
            guard anchors[.logButton] != nil || anchors[.dialRing] != nil else { return nil }
            return AnyView(
                NeonLaser(progress: progress, source: anchors[.logButton], ring: anchors[.dialRing], dim: look.dimFlashingLights))
        }
    }

    func transcript(_ role: TranscriptRole) -> TranscriptStyle { NeonParts.transcript(role) }

    func transcriptEdge(_ role: TranscriptRole, look: Look) -> AnyView? { NeonParts.transcriptEdge(role, look: look, glow: .blurred) }

    func pressSpan(_ part: SkinPart, look: Look) -> TimeInterval {
        NeonParts.outline(part, look: look) == nil ? 0 : NeonPress.span
    }

    func press(_ part: SkinPart, phase: SkinPressPhase, look: Look) -> AnyView? {
        guard phase.sinceDown.isFinite, phase.sinceDown < NeonPress.span + 0.6,
            let outline = NeonParts.outline(part, look: look)
        else { return nil }
        return AnyView(NeonPressLayer(part: part, phase: phase, look: look, outline: outline))
    }

    func pressHaptic(_ part: SkinPart) -> Haptic? {
        switch part {
        case .choiceRow, .linkRow, .card, .chip, .chipOn, .segment, .segmentOn, .place, .placeOn, .glyph: .neonRowPress
        case .field, .bar: nil
        default: .neonPress
        }
    }

    func chartLook(look: Look) -> ChartLook {
        var chart = ChartLook.standard(look)
        chart.glow = [SkinShadow(look.palette.accent.color.opacity(0.55), radius: 4)]
        return chart
    }

    func transitionSpan(_ transition: SkinTransition, look: Look) -> TimeInterval {
        switch transition {
        case .pagePushed: 0.42
        case .pagePopped, .placeSwitched: 0.3
        case .pageTurned, .pageTurnedBack: 0.36
        }
    }

    func transition(_ transition: SkinTransition, look: Look, progress: Double, leaving: Image?) -> AnyView? {
        AnyView(NeonTransitionLayer(transition: transition, progress: progress, look: look, leaving: leaving))
    }

    func notice(_ look: Look) -> (ground: RGBA, ink: RGBA) { (look.palette.surface, look.palette.text) }

    /// The sign's own tubes; cards and buttons scroll into view too often to flicker every time.
    func arrivalSpan(_ part: SkinPart) -> TimeInterval {
        switch part {
        case .bar, .logButton, .placeOn, .undoBar: 0.5
        default: 0
        }
    }

    func arrival(_ part: SkinPart, progress: Double) -> Double {
        NeonSign.strike(progress, from: part == .bar ? 0 : part == .logButton ? 0.16 : 0.3, span: 0.6)
    }
}

/// The outrun night. `sun` is how bright its sun may be.
struct NeonNight: View {
    let t: TimeInterval
    var sun: Double = NeonGround.ceiling
    var rise: Double = 1
    var lit: Double = 1

    /// Orange as the old app's, behind cards.
    static let sunBehindCards = 0.34

    var body: some View {
        ShaderFill(t: t) { size, scale, time in
            ShaderLibrary.neonBackdrop(size, scale, time, .float(sun), .float(rise), .float(lit), star)
        }
        .overlay { GeometryReader { geo in Color.clear.onAppear { window = geo.size }.onChange(of: geo.size) { window = $1 } } }
    }

    @State private var window = CGSize(width: 402, height: 874)

    private var star: Shader.Argument {
        guard let s = NeonShootingStar.streak(at: t) else { return .float4(0, 0, 0, -1) }
        return .float4(
            window.width * (0.35 + 0.55 * NeonHash.unit(s.window, 3)), window.height * (0.05 + 0.22 * NeonHash.unit(s.window, 4)),
            .pi * (1.06 + 0.06 * NeonHash.unit(s.window, 5)), s.p)
    }
}

/// Theme chosen (3.0 s): dark in 0.27 s, `NEON` strikes letter by letter in pink and cyan, an underline, then the
/// screen comes back in six bands from the top.
struct NeonSign: View {
    let progress: Double
    /// The look being left, which goes dark before the new one shows.
    var leaving: Image?

    var body: some View {
        GeometryReader { geo in
            let p = progress
            let dark = min(1, p / 0.09)
            let size = min(0.2 * geo.size.width, 120)
            ZStack {
                if dark < 1, let leaving {
                    leaving.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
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

/// Launch (2.2 s): the sun and stars rise out of black and the floor lights, then the app strikes on over them like a
/// sign, between 68% and 94%.
struct NeonSunrise: View {
    let progress: Double
    let dim: Bool

    var body: some View {
        let up = min(1, max(0, (progress - 0.06) / 0.5))
        let on = dim ? min(1, max(0, (progress - 0.68) / 0.26)) : NeonSign.strike(progress, from: 0.68, span: 0.26)
        NeonNight(t: progress * 2.2, sun: 1, rise: 1 - pow(1 - up, 3), lit: min(1, progress / 0.3))
            .opacity(1 - on)
    }
}
