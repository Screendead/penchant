import SwiftUI

/// Neon without motion or shaders: what widgets, the Lock Screen and the Watch draw, and the app's fallback until
/// its full skin registers. Tubes keep their colours and a still glow of wide faint strokes, never a blur.
public struct NeonStill: Skin {
    public init() {}

    public func chrome(_ part: SkinPart, pressed: Bool, look: Look, t: TimeInterval) -> AnyView? {
        NeonParts.chrome(part, pressed: pressed, look: look, t: nil, glow: .still)
    }

    public func dialFace(look: Look, t: TimeInterval, diameter: CGFloat, beads: [SkinBead]) -> AnyView? {
        AnyView(NeonRing(diameter: diameter, comet: nil, glow: .still))
    }

    public func transcript(_ role: TranscriptRole) -> TranscriptStyle { NeonParts.transcript(role) }
}

/// The brightest the backdrop may be, as WCAG relative luminance. Over `ceiling` (its fills and glows) `muted` and
/// `danger`, the dimmest text inks, keep 4.5:1; over `hairlineCeiling` (stars, line cores) `text` keeps 4.5:1 and
/// `muted` 3:1. `Neon.metal` holds
/// the same two numbers and must change with them.
public enum NeonGround {
    public static let ceiling = 0.05
    public static let hairlineCeiling = 0.11
}

/// A tube's light: a blur in the app, wide faint strokes where blurs are not drawn.
public enum NeonGlow: Sendable { case blurred, still }

/// The one tube every lit outline draws (`keep-themes.md` 5.3): glass, glow, core and the hot centre line. Power 0 is
/// off, 1 lit, above 1 a flash.
public struct NeonTube<S: Shape>: View {
    let shape: S
    let ink: NeonTubeInk
    let width: CGFloat
    let power: Double
    let spread: Double
    let glow: NeonGlow
    let glass: Bool
    let rounded: Bool

    /// `rounded` ends and bends the tube round: for open runs, as a glyph's.
    public init(
        _ shape: S, ink: NeonTubeInk, width: CGFloat, power: Double = 1, spread: Double = 1, glow: NeonGlow,
        glass: Bool = true, rounded: Bool = false
    ) {
        self.shape = shape
        self.ink = ink
        self.width = width
        self.power = power
        self.spread = spread
        self.glow = glow
        self.glass = glass
        self.rounded = rounded
    }

    private func line(_ width: CGFloat) -> StrokeStyle {
        rounded ? StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round) : StrokeStyle(lineWidth: width)
    }

    public var body: some View {
        let lit = min(power, 1)
        let flash = max(power - 1, 0)
        let hot = 0.85 * smoothstep(0.45, 1, power)
        ZStack {
            if glass {
                shape.stroke(NeonInk.glass.color, style: line(width + 1.2)).opacity(0.9 - 0.5 * lit)
            }
            Group {
                switch glow {
                case .blurred:
                    shape.stroke(ink.style, style: line(3 * width)).opacity(0.5).blur(radius: (5 + 2 * width) * spread)
                    shape.stroke(ink.style, style: line(1.8 * width)).opacity(0.95).blur(radius: 1 + 0.8 * width)
                case .still:
                    shape.stroke(ink.style, style: line((3 + 4 * spread) * width)).opacity(0.10)
                    shape.stroke(ink.style, style: line(3 * width)).opacity(0.18)
                    shape.stroke(ink.style, style: line(1.8 * width)).opacity(0.35)
                }
            }
            .opacity(min(1, lit * 0.85 * (1 + 0.6 * min(flash, 1))))
            .blendMode(.plusLighter)
            shape.stroke(ink.coreStyle, style: line(width)).opacity(lit)
            if hot > 0 {
                shape.stroke(Color.white, style: line(width * (0.38 + 0.4 * min(1, flash)))).opacity(hot)
            }
        }
        .allowsHitTesting(false)
    }
}

/// The tube colours (`keep-themes.md` 5.3): pink, cyan, dusk (pink to cyan on the diagonal) and the dial ring's sweep.
public enum NeonTubeInk: Sendable {
    case pink, cyan, dusk, ring

    public var style: AnyShapeStyle {
        switch self {
        case .pink: AnyShapeStyle(NeonInk.pink.color)
        case .cyan: AnyShapeStyle(NeonInk.cyan.color)
        case .dusk:
            AnyShapeStyle(
                LinearGradient(colors: [NeonInk.pink.color, NeonInk.cyan.color], startPoint: .topLeading, endPoint: .bottomTrailing))
        case .ring:
            AnyShapeStyle(
                AngularGradient(
                    stops: [
                        .init(color: NeonInk.pink.color, location: 0), .init(color: NeonInk.violet.color, location: 0.35),
                        .init(color: NeonInk.cyan.color, location: 0.7), .init(color: NeonInk.pink.color, location: 1),
                    ], center: .center, angle: .degrees(-90)))
        }
    }

    /// The ink lerped 18% towards white.
    var coreStyle: AnyShapeStyle {
        switch self {
        case .pink: AnyShapeStyle(NeonInk.pink.whitened(0.18))
        case .cyan: AnyShapeStyle(NeonInk.cyan.whitened(0.18))
        case .dusk, .ring: style
        }
    }
}

extension RGBA {
    func whitened(_ k: Double) -> Color {
        func mix(_ v: UInt8) -> Double { Double(v) / 255 * (1 - k) + k }
        return Color(.sRGB, red: mix(r), green: mix(g), blue: mix(b), opacity: alpha)
    }
}

private func smoothstep(_ a: Double, _ b: Double, _ x: Double) -> Double {
    let t = min(max((x - a) / (b - a), 0), 1)
    return t * t * (3 - 2 * t)
}

/// The parts at rest and held (`keep-themes.md` 5.4), shared by the app's skin and the still one.
public enum NeonParts {
    /// `t` turns the Log button's glint; nil holds it off.
    @MainActor public static func chrome(_ part: SkinPart, pressed: Bool, look: Look, t: TimeInterval?, glow: NeonGlow) -> AnyView? {
        let held = capped(pressed ? heldPower(part) : 1, look)
        switch part {
        case .primaryButton:
            return AnyView(
                ZStack {
                    Capsule().fill(
                        LinearGradient(
                            stops: [
                                .init(color: .white.opacity(0.2), location: 0), .init(color: .clear, location: 0.5),
                                .init(color: Color(.sRGB, red: 0.07, green: 0, blue: 0.13, opacity: 0.15), location: 1),
                            ], startPoint: .top, endPoint: .bottom))
                    NeonTube(Capsule(), ink: .pink, width: 2, power: held, spread: 0.25, glow: glow)
                })
        case .roundButton:
            return AnyView(NeonTube(Circle().inset(by: 1), ink: .cyan, width: 2, power: held, glow: glow))
        case .field:
            return AnyView(NeonTube(Capsule().inset(by: 0.5), ink: .cyan, width: 2, power: 1, glow: glow))
        case .choiceRow:
            let shape = RoundedRectangle(cornerRadius: look.corner(Radius.tile))
            return AnyView(NeonTube(shape, ink: .dusk, width: 1.5, power: pressed ? held : 0.62, glow: glow))
        case .linkRow:
            guard pressed else { return nil }
            let shape = RoundedRectangle(cornerRadius: look.corner(Radius.tile)).inset(by: 3)
            return AnyView(NeonTube(shape, ink: .cyan, width: 1.5, power: held, glow: glow))
        case .undoBar:
            return AnyView(NeonTube(RoundedRectangle(cornerRadius: 16), ink: .cyan, width: 1.6, power: 1, glow: glow))
        case .quietButton:
            guard pressed else { return nil }
            return AnyView(NeonTube(Underline(), ink: .pink, width: 1.6, power: held, glow: glow, glass: false))
        case .logButton:
            return AnyView(NeonLogRings(power: held, t: look.reduceMotion ? nil : t, glow: glow, ground: look.palette.bg.color))
        case .bar:
            return AnyView(NeonTube(TopEdge(), ink: .pink, width: 1.2, power: 0.6, glow: glow, glass: false))
        case .chip, .stepper:
            return nil
        }
    }

    /// Under Dim Flashing Lights nothing passes power 1.
    public static func capped(_ power: Double, _ look: Look) -> Double {
        look.dimFlashingLights ? min(power, 1) : power
    }

    /// The least power while the finger is down: rows and tiles 1.2, the rest 1.4.
    public static func heldPower(_ part: SkinPart) -> Double {
        switch part {
        case .choiceRow, .linkRow: 1.2
        default: 1.4
        }
    }

    /// The tube a part's press lights, and its ink; nil for parts with no tube.
    @MainActor public static func outline(_ part: SkinPart, look: Look) -> (shape: AnyShape, ink: NeonTubeInk, width: CGFloat)? {
        switch part {
        case .primaryButton: (AnyShape(Capsule()), .pink, 2)
        case .roundButton: (AnyShape(Circle().inset(by: 1)), .cyan, 2)
        case .logButton: (AnyShape(Circle().inset(by: NeonLogRings.inner)), .pink, 2.2)
        case .choiceRow: (AnyShape(RoundedRectangle(cornerRadius: look.corner(Radius.tile))), .dusk, 1.5)
        case .linkRow: (AnyShape(RoundedRectangle(cornerRadius: look.corner(Radius.tile)).inset(by: 3)), .cyan, 1.5)
        case .undoBar: (AnyShape(RoundedRectangle(cornerRadius: 16)), .cyan, 1.6)
        case .quietButton: (AnyShape(Underline()), .pink, 1.6)
        case .field, .bar, .chip, .stepper: nil
        }
    }

    public static func transcript(_ role: TranscriptRole) -> TranscriptStyle {
        switch role {
        case .person: TranscriptStyle(shape: .outline)
        case .coach: TranscriptStyle(shape: .glass)
        case .working: TranscriptStyle(shape: .glass, ink: .muted)
        case .action: TranscriptStyle(shape: .outline, type: TypeScale.label)
        }
    }
}

/// A quiet button's held line: up to 160 pt, 6 pt above the bottom.
private struct Underline: Shape {
    func path(in rect: CGRect) -> Path {
        let w = min(rect.width, 160)
        return Path { p in
            p.move(to: CGPoint(x: rect.midX - w / 2, y: rect.maxY - 6))
            p.addLine(to: CGPoint(x: rect.midX + w / 2, y: rect.maxY - 6))
        }
    }
}

private struct TopEdge: Shape {
    func path(in rect: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        }
    }
}

/// The Log button's two rings and a glint that rounds the outer one every 4 s. Both stand inside the button's
/// bounds, so the row's gaps are the layout's: the cyan ring on the edge, the pink round the disc `inner` points in,
/// and `ground` between them over the button's own fill.
struct NeonLogRings: View {
    let power: Double
    let t: TimeInterval?
    let glow: NeonGlow
    let ground: Color

    static let outer: CGFloat = 1
    static let inner: CGFloat = 5

    var body: some View {
        GeometryReader { geo in
            let r = min(geo.size.width, geo.size.height) / 2 - Self.outer
            let c = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            ZStack {
                Circle().inset(by: Self.inner / 2).stroke(ground, lineWidth: Self.inner)
                NeonTube(Circle().inset(by: Self.inner), ink: .pink, width: 2.2, power: power, spread: 0.5, glow: glow)
                NeonTube(Circle().inset(by: Self.outer), ink: .cyan, width: 1.2, power: power * 0.8, spread: 0.5, glow: glow)
                if let t {
                    let head = t.truncatingRemainder(dividingBy: 4) / 4 * 2 * .pi - .pi / 2
                    ForEach(0..<6, id: \.self) { i in
                        let end = head - Double(i) * 0.1
                        Path { p in
                            p.addArc(center: c, radius: r, startAngle: .radians(end - 0.1), endAngle: .radians(end), clockwise: false)
                        }
                        .stroke(Color.white.opacity(0.7 * (1 - Double(i) / 6)), lineWidth: 1.6)
                    }
                }
            }
        }
    }
}

/// The dial's ring as a tube at 134 of 320 units with 24 hour ticks inside it, and the comet when `comet` (its head,
/// radians clockwise from the top) is set.
public struct NeonRing: View {
    let diameter: CGFloat
    let comet: Double?
    let glow: NeonGlow

    public init(diameter: CGFloat, comet: Double?, glow: NeonGlow) {
        self.diameter = diameter
        self.comet = comet
        self.glow = glow
    }

    public var body: some View {
        let scale = diameter / DialGeometry.diameter
        let r = 134 * scale
        let w = max(2.4 * scale, 1.2)
        ZStack {
            NeonTube(Circle().inset(by: diameter / 2 - r), ink: .ring, width: w, glow: glow)
            Canvas { context, size in
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                for hour in 0..<24 {
                    let a = Double(hour) / 24 * 2 * .pi - .pi / 2
                    let major = hour % 6 == 0
                    let inner = r - (major ? 15 : 11) * scale, outer = r - 7 * scale
                    var p = Path()
                    p.move(to: CGPoint(x: c.x + inner * cos(a), y: c.y + inner * sin(a)))
                    p.addLine(to: CGPoint(x: c.x + outer * cos(a), y: c.y + outer * sin(a)))
                    context.stroke(
                        p, with: .color(NeonInk.cyan.color.opacity(major ? 0.75 : 0.32)),
                        lineWidth: (major ? 1.8 : 1.1) * max(scale, 0.6))
                }
                guard let comet else { return }
                for k in 0..<14 {
                    let f = Double(k) / 14
                    let end = comet - Double(k) * 0.085 - .pi / 2
                    var p = Path()
                    p.addArc(center: c, radius: r, startAngle: .radians(end - 0.09), endAngle: .radians(end), clockwise: false)
                    let ink = Color(
                        .sRGB, red: 1 - f * (1 - 0x19 / 255.0), green: 1 - f * (1 - 0xE6 / 255.0), blue: 1,
                        opacity: 0.85 * (1 - f) * (1 - f))
                    context.stroke(p, with: .color(ink), lineWidth: w * (1.5 - f))
                }
                let head = CGPoint(x: c.x + r * cos(comet - .pi / 2), y: c.y + r * sin(comet - .pi / 2))
                let sprite = 4.5 * w
                context.fill(
                    Path(ellipseIn: CGRect(x: head.x - sprite, y: head.y - sprite, width: 2 * sprite, height: 2 * sprite)),
                    with: .radialGradient(
                        Gradient(colors: [.white.opacity(0.9), NeonInk.cyan.color.opacity(0.35), .clear]), center: head,
                        startRadius: 0, endRadius: sprite))
            }
            .blendMode(.plusLighter)
        }
        .frame(width: diameter, height: diameter)
    }
}
