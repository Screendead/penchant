import SwiftUI

/// Neon without motion or shaders: what widgets, the Lock Screen and the Watch draw, and the app's fallback until
/// its full skin registers. Tubes keep their colours and a still glow of wide faint strokes, never a blur.
public struct NeonStill: Skin {
    public init() {}

    public func chrome(_ part: SkinPart, pressed: Bool, look: Look) -> AnyView? {
        NeonParts.chrome(part, pressed: pressed, look: look, glow: .still)
    }

    public func drawsEdge(_ part: SkinPart) -> Bool { NeonParts.drawsEdge(part) }

    public func dialRest(look: Look, diameter: CGFloat) -> AnyView? { AnyView(NeonRing(diameter: diameter, glow: .still)) }

    public func card(_ card: SkinCard, look: Look) -> AnyView? { NeonParts.card(card, look: look, glow: .still) }

    public func notice(_ look: Look) -> (ground: RGBA, ink: RGBA) { (look.palette.surface, look.palette.text) }

    public func tallCard(_ card: SkinCard, look: Look) -> AnyView? { NeonParts.tallCard(card, look: look) }

    public var drawsCardEdge: Bool { true }

    public func transcript(_ role: TranscriptRole) -> TranscriptStyle { NeonParts.transcript(role) }

    public func transcriptEdge(_ role: TranscriptRole, look: Look) -> AnyView? { NeonParts.transcriptEdge(role, look: look, glow: .still) }
}

/// The brightest the backdrop may be under bare words, as WCAG relative luminance. Over `ceiling` (its fills and glows) `muted` and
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
/// off, 1 lit, above 1 a flash. All of it is one picture, blurred when it is drawn and never again, so a screenful of
/// tubes over a moving backdrop costs what as many images would.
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

    private var halo: CGFloat { (5 + 2 * width) * spread }
    /// How far the light falls outside the shape.
    private var reach: CGFloat { (1.5 * width + 2.6 * max(halo, 1 + 0.8 * width) + 2).rounded(.up) }

    public var body: some View {
        let reach = reach
        Canvas { context, size in
            draw(&context, in: CGRect(x: reach, y: reach, width: size.width - 2 * reach, height: size.height - 2 * reach))
        }
        .padding(-reach)
        .allowsHitTesting(false)
    }

    private func draw(_ context: inout GraphicsContext, in rect: CGRect) {
        guard rect.width >= 0, rect.height >= 0 else { return }
        let path = shape.path(in: rect)
        let lit = min(power, 1)
        let flash = max(power - 1, 0)
        let hot = 0.85 * smoothstep(0.45, 1, power)
        let shading = ink.shading(in: rect)
        if glass {
            context.stroke(path, with: .color(NeonInk.glass.color.opacity(0.9 - 0.5 * lit)), style: line(width + 1.2))
        }
        var light = context
        light.blendMode = .plusLighter
        light.opacity = min(1, lit * 0.85 * (1 + 0.6 * min(flash, 1)))
        func shine(_ w: CGFloat, _ alpha: Double, blur: CGFloat = 0) {
            var one = light
            one.opacity *= alpha
            if blur > 0 { one.addFilter(.blur(radius: blur)) }
            one.stroke(path, with: shading, style: line(w))
        }
        switch glow {
        case .blurred:
            shine(3 * width, 0.5, blur: halo)
            shine(1.8 * width, 0.95, blur: 1 + 0.8 * width)
        case .still:
            shine((3 + 4 * spread) * width, 0.10)
            shine(3 * width, 0.18)
            shine(1.8 * width, 0.35)
        }
        var core = context
        core.opacity = lit
        core.stroke(path, with: ink.shading(in: rect, whitened: 0.18), style: line(width))
        if hot > 0 {
            context.stroke(path, with: .color(.white.opacity(hot)), style: line(width * (0.38 + 0.4 * min(1, flash))))
        }
    }
}

/// The tube colours (`keep-themes.md` 5.3): pink, cyan, dusk (pink to cyan on the diagonal) and the dial ring's sweep.
public enum NeonTubeInk: Sendable {
    case pink, cyan, dusk, ring
    /// A tube in one of training's hues.
    case hue(RGBA)

    public var style: AnyShapeStyle {
        switch self {
        case .pink: AnyShapeStyle(NeonInk.pink.color)
        case .cyan: AnyShapeStyle(NeonInk.cyan.color)
        case .hue(let ink): AnyShapeStyle(ink.color)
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

    /// The same ink for a canvas; `whitened` lerps a plain colour towards white.
    func shading(in rect: CGRect, whitened: Double = 0) -> GraphicsContext.Shading {
        switch self {
        case .pink: .color(NeonInk.pink.whitened(whitened))
        case .cyan: .color(NeonInk.cyan.whitened(whitened))
        case .hue(let ink): .color(ink.whitened(whitened))
        case .dusk:
            .linearGradient(
                Gradient(colors: [NeonInk.pink.color, NeonInk.cyan.color]), startPoint: rect.origin,
                endPoint: CGPoint(x: rect.maxX, y: rect.maxY))
        case .ring:
            .conicGradient(
                Gradient(stops: [
                    .init(color: NeonInk.pink.color, location: 0), .init(color: NeonInk.violet.color, location: 0.35),
                    .init(color: NeonInk.cyan.color, location: 0.7), .init(color: NeonInk.pink.color, location: 1),
                ]), center: CGPoint(x: rect.midX, y: rect.midY), angle: .degrees(-90))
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
    public static func drawsEdge(_ part: SkinPart) -> Bool {
        switch part {
        case .secondButton, .roundButton, .field, .choiceRow, .undoBar: true
        default: false
        }
    }

    /// A pane of dark glass in a pink-to-cyan tube; the card's own surface is the glass.
    @MainActor public static func card(_ card: SkinCard, look: Look, glow: NeonGlow) -> AnyView? {
        let shape = RoundedRectangle(cornerRadius: look.corner(card.radius))
        return AnyView(
            ZStack {
                shape.fill(
                    LinearGradient(
                        stops: [.init(color: .white.opacity(0.055), location: 0), .init(color: .clear, location: 0.35)],
                        startPoint: .top, endPoint: .bottom))
                NeonTube(shape, ink: .dusk, width: 1.5, power: card == .needCard ? 0.9 : 0.68, spread: 1.6, glow: glow)
            })
    }

    @MainActor public static func tallCard(_ card: SkinCard, look: Look) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: look.corner(card.radius))
        let ink = NeonTubeInk.dusk.style
        return AnyView(
            ZStack {
                shape.stroke(ink, lineWidth: 9).opacity(0.1)
                shape.stroke(ink, lineWidth: 5).opacity(0.18)
                shape.stroke(ink, lineWidth: 1.5).opacity(0.8)
            })
    }

    @MainActor public static func chrome(_ part: SkinPart, pressed: Bool, look: Look, glow: NeonGlow) -> AnyView? {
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
        case .secondButton:
            return AnyView(NeonTube(Capsule(), ink: .cyan, width: 2, power: held, spread: 0.5, glow: glow))
        case .chipOn, .segmentOn:
            return AnyView(NeonTube(Capsule(), ink: .pink, width: 1.6, power: held, spread: 0.4, glow: glow))
        case .chip, .segment:
            guard pressed else { return nil }
            return AnyView(NeonTube(Capsule(), ink: .cyan, width: 1.6, power: held, spread: 0.6, glow: glow))
        case .glyph:
            guard pressed else { return nil }
            return AnyView(NeonTube(Circle().inset(by: 3), ink: .cyan, width: 1.6, power: held, glow: glow))
        case .card:
            guard pressed else { return nil }
            return AnyView(NeonTube(RoundedRectangle(cornerRadius: look.corner(Radius.tile)), ink: .dusk, width: 1.5, power: held, glow: glow))
        case .placeOn:
            return AnyView(NeonTube(placeShape(look), ink: .pink, width: 1.6, power: held, glow: glow))
        case .place:
            guard pressed else { return nil }
            return AnyView(NeonTube(placeShape(look), ink: .pink, width: 1.6, power: held, glow: glow))
        case .roundButton:
            return AnyView(NeonTube(Circle().inset(by: 1), ink: .cyan, width: 2, power: held, glow: glow))
        case .field:
            return AnyView(NeonTube(FieldEdge(tall: look.corner(Radius.card)), ink: .cyan, width: 2, power: 1, glow: glow))
        case .choiceRow:
            let shape = RoundedRectangle(cornerRadius: look.corner(Radius.tile))
            return AnyView(NeonTube(shape, ink: .dusk, width: 1.5, power: pressed ? held : 0.62, glow: glow))
        case .linkRow:
            guard pressed else { return nil }
            let shape = RoundedRectangle(cornerRadius: look.corner(Radius.tile)).inset(by: 3)
            return AnyView(NeonTube(shape, ink: .cyan, width: 1.5, power: held, glow: glow))
        case .undoBar:
            return AnyView(NeonTube(RoundedRectangle(cornerRadius: look.corner(Radius.tile)), ink: .cyan, width: 1.6, power: 1, glow: glow))
        case .quietButton:
            guard pressed else { return nil }
            return AnyView(NeonTube(Underline(), ink: .pink, width: 1.6, power: held, glow: glow, glass: false))
        case .logButton:
            return AnyView(NeonLogRings(power: held, glow: glow, ground: look.palette.bg.color))
        case .bar:
            return AnyView(NeonTube(TopEdge(), ink: .pink, width: 1.2, power: 0.6, glow: glow, glass: false))
        }
    }

    static func placeShape(_ look: Look) -> some InsettableShape {
        RoundedRectangle(cornerRadius: look.corner(Radius.tile)).inset(by: 2)
    }

    /// Under Dim Flashing Lights nothing passes power 1.
    public static func capped(_ power: Double, _ look: Look) -> Double {
        look.dimFlashingLights ? min(power, 1) : power
    }

    /// The least power while the finger is down: rows and tiles 1.2, the rest 1.4.
    public static func heldPower(_ part: SkinPart) -> Double {
        switch part {
        case .choiceRow, .linkRow, .card, .segment, .segmentOn: 1.2
        default: 1.4
        }
    }

    /// The tube a part's press lights, and its ink; nil for parts with no tube.
    @MainActor public static func outline(_ part: SkinPart, look: Look) -> (shape: AnyShape, ink: NeonTubeInk, width: CGFloat)? {
        switch part {
        case .primaryButton: (AnyShape(Capsule()), .pink, 2)
        case .secondButton: (AnyShape(Capsule()), .cyan, 2)
        case .chip, .segment: (AnyShape(Capsule()), .cyan, 1.6)
        case .chipOn, .segmentOn: (AnyShape(Capsule()), .pink, 1.6)
        case .glyph: (AnyShape(Circle().inset(by: 3)), .cyan, 1.6)
        case .place, .placeOn: (AnyShape(placeShape(look)), .pink, 1.6)
        case .roundButton: (AnyShape(Circle().inset(by: 1)), .cyan, 2)
        case .logButton: (AnyShape(Circle().inset(by: NeonLogRings.inner)), .pink, 2.2)
        case .choiceRow, .card: (AnyShape(RoundedRectangle(cornerRadius: look.corner(Radius.tile))), .dusk, 1.5)
        case .linkRow: (AnyShape(RoundedRectangle(cornerRadius: look.corner(Radius.tile)).inset(by: 3)), .cyan, 1.5)
        case .undoBar: (AnyShape(RoundedRectangle(cornerRadius: look.corner(Radius.tile))), .cyan, 1.6)
        case .quietButton: (AnyShape(Underline()), .pink, 1.6)
        case .field, .bar: nil
        }
    }

    /// The person's lines in a cyan tube, the coach's in a dim dusk one.
    @MainActor public static func transcriptEdge(_ role: TranscriptRole, look: Look, glow: NeonGlow) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: look.corner(Radius.card))
        return AnyView(
            role == .person
                ? NeonTube(shape, ink: .cyan, width: 1.5, power: 0.8, spread: 0.7, glow: glow)
                : NeonTube(shape, ink: .dusk, width: 1.2, power: 0.5, spread: 0.8, glow: glow))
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

/// The Log button's two rings. Both stand inside the button's bounds, so the row's gaps are the layout's: the cyan
/// ring on the edge, the pink round the disc `inner` points in, and `ground` between them over the button's own fill.
struct NeonLogRings: View {
    let power: Double
    let glow: NeonGlow
    let ground: Color

    static let outer: CGFloat = 1
    static let inner: CGFloat = 5

    var body: some View {
        ZStack {
            Circle().inset(by: Self.inner / 2).stroke(ground, lineWidth: Self.inner)
            NeonTube(Circle().inset(by: Self.inner), ink: .pink, width: 2.2, power: power, spread: 0.9, glow: glow)
            NeonTube(Circle().inset(by: Self.outer), ink: .cyan, width: 1.4, power: power, spread: 1.1, glow: glow)
        }
    }
}

/// The glint that rounds the Log button's outer ring every 4 s.
public struct NeonGlint: View {
    let t: TimeInterval

    public init(t: TimeInterval) { self.t = t }

    public var body: some View {
        Canvas { context, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let r = min(size.width, size.height) / 2 - NeonLogRings.outer
            let head = t.truncatingRemainder(dividingBy: 4) / 4 * 2 * .pi - .pi / 2
            for i in 0..<6 {
                let end = head - Double(i) * 0.1
                var arc = Path()
                arc.addArc(center: c, radius: r, startAngle: .radians(end - 0.1), endAngle: .radians(end), clockwise: false)
                context.stroke(arc, with: .color(.white.opacity(0.7 * (1 - Double(i) / 6))), lineWidth: 1.6)
            }
        }
    }
}

/// The dial's ring as a tube at 134 of 320 units with 24 hour ticks inside it.
public struct NeonRing: View {
    let diameter: CGFloat
    let glow: NeonGlow

    static let radius: CGFloat = 134

    public init(diameter: CGFloat, glow: NeonGlow) {
        self.diameter = diameter
        self.glow = glow
    }

    static func width(_ diameter: CGFloat) -> CGFloat { max(2.4 * diameter / DialGeometry.diameter, 1.2) }

    public var body: some View {
        let scale = diameter / DialGeometry.diameter
        let r = Self.radius * scale
        ZStack {
            NeonTube(Circle().inset(by: diameter / 2 - r), ink: .ring, width: Self.width(diameter), glow: glow)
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
            }
        }
        .frame(width: diameter, height: diameter)
    }
}

/// The comet on the dial's ring, its head at `angle` radians clockwise from the top.
public struct NeonComet: View {
    let diameter: CGFloat
    let angle: Double

    public init(diameter: CGFloat, angle: Double) {
        self.diameter = diameter
        self.angle = angle
    }

    public var body: some View {
        let r = NeonRing.radius * diameter / DialGeometry.diameter
        let w = NeonRing.width(diameter)
        Canvas { context, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            for k in 0..<14 {
                let f = Double(k) / 14
                let end = angle - Double(k) * 0.085 - .pi / 2
                var p = Path()
                p.addArc(center: c, radius: r, startAngle: .radians(end - 0.09), endAngle: .radians(end), clockwise: false)
                let ink = Color(
                    .sRGB, red: 1 - f * (1 - 0x19 / 255.0), green: 1 - f * (1 - 0xE6 / 255.0), blue: 1,
                    opacity: 0.85 * (1 - f) * (1 - f))
                context.stroke(p, with: .color(ink), lineWidth: w * (1.5 - f))
            }
            let head = CGPoint(x: c.x + r * cos(angle - .pi / 2), y: c.y + r * sin(angle - .pi / 2))
            let sprite = 4.5 * w
            context.fill(
                Path(ellipseIn: CGRect(x: head.x - sprite, y: head.y - sprite, width: 2 * sprite, height: 2 * sprite)),
                with: .radialGradient(
                    Gradient(colors: [.white.opacity(0.9), NeonInk.cyan.color.opacity(0.35), .clear]), center: head,
                    startRadius: 0, endRadius: sprite))
        }
        .frame(width: diameter, height: diameter)
    }
}

/// A pill for a field of one line, a card's corners for one of several, as the box behind it is cut.
private struct FieldEdge: Shape {
    let tall: CGFloat

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: 0.5, dy: 0.5)
        return Path(roundedRect: r, cornerRadius: rect.height > 1.3 * Sizes.pillHeight ? tall : r.height / 2, style: .continuous)
    }
}
