import Engine
import Kit
import SwiftUI

/// A medal's emblem and tier. Tiers are told apart by the rim: 0 a plain disc, 1 a second ring, 2 a scalloped rim, 3 a
/// starburst rim with a laurel.
struct MedalFace: Equatable {
    enum Emblem { case first, week, streak, sessions, hours, distance, block, best, madeGood, commendation }
    let emblem: Emblem
    let tier: Int

    init(_ emblem: Emblem, _ tier: Int) { (self.emblem, self.tier) = (emblem, tier) }

    init(id: String) {
        let tier = { (steps: [String]) in steps.firstIndex { id.hasSuffix("-\($0)") } ?? 0 }
        self =
            switch id {
            case "first-session": .init(.first, 0)
            case "first-full-week": .init(.week, 1)
            case "made-good": .init(.madeGood, 2)
            case _ where id.hasPrefix("streak-"): .init(.streak, tier(["4", "12", "26", "52"]))
            case _ where id.hasPrefix("sessions-"): .init(.sessions, tier(["10", "50", "100"]) + 1)
            case _ where id.hasPrefix("hours-"): .init(.hours, tier(["10", "25", "50", "100"]))
            case _ where id.hasPrefix("km-"): .init(.distance, tier(["50", "100", "250", "500"]))
            case _ where id.hasPrefix("block-"): .init(.block, 1)
            case _ where id.hasPrefix("pb-"): .init(.best, 2)
            default: .init(.commendation, 3)
            }
    }
}

/// A medal in the theme: earned, a filled disc in the accent with its emblem cut in the paper colour and a ribbon; still to
/// earn, a faint outline.
struct MedalGlyph: View {
    let face: MedalFace
    var earned = true
    var size: CGFloat = 64
    /// 0 to 1: a sheen across the face, as it is awarded.
    var sheen = 0.0
    @Environment(\.look) private var look

    var body: some View {
        Canvas { ctx, box in draw(&ctx, min(box.width, box.height)) }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }

    private func draw(_ ctx: inout GraphicsContext, _ s: CGFloat) {
        let accent = look.palette.accent, ink = look.palette.text, paper = look.palette.onAccent
        let c = CGPoint(x: s / 2, y: s * 0.44), r = s * 0.36, stroke = max(1.2, s * 0.03)
        if earned {
            for side in [-1.0, 1.0] {
                let x0 = c.x + side * r * 0.18, x1 = c.x + side * r * 0.62, top = c.y + r * 0.55, bottom = s * 0.97, w = r * 0.32
                ctx.fill(
                    polygon([(x0 - w / 2, top), (x0 + w / 2, top), (x1 + w / 2, bottom), (x1, bottom - w * 0.45), (x1 - w / 2, bottom)]),
                    with: .color(accent.color.mix(with: ink.color, by: 0.45)))
            }
        }
        let rim = rim(c, r)
        if earned {
            ctx.fill(
                rim,
                with: .radialGradient(
                    Gradient(colors: [accent.color.mix(with: paper.color, by: 0.22), accent.color, accent.color.mix(with: ink.color, by: 0.28)]),
                    center: CGPoint(x: c.x - r * 0.35, y: c.y - r * 0.45), startRadius: 0, endRadius: r * 1.6))
            ctx.stroke(rim, with: .color(accent.color.mix(with: ink.color, by: 0.4)), lineWidth: stroke * 0.6)
        } else {
            ctx.fill(rim, with: .color(look.palette.surface.color))
            ctx.stroke(rim, with: .color(look.palette.outline.color), lineWidth: stroke * 0.8)
        }
        let mark = earned ? paper.color : look.palette.outline.color
        if face.tier >= 1 { ctx.stroke(circle(c, r * 0.78), with: .color(mark.opacity(earned ? 0.55 : 1)), lineWidth: stroke * 0.55) }
        if face.tier >= 3 {
            for side in [-1.0, 1.0] {
                for i in 0..<5 {
                    let a = Double.pi / 2 + side * (0.55 + Double(i) * 0.32)
                    var leaf = ctx
                    leaf.translateBy(x: c.x + cos(a) * r * 0.67, y: c.y + sin(a) * r * 0.67)
                    leaf.rotate(by: .radians(a + side * 0.9))
                    leaf.fill(
                        Path(ellipseIn: CGRect(x: -stroke * 1.6, y: -stroke * 0.7, width: stroke * 3.2, height: stroke * 1.4)),
                        with: .color(mark.opacity(earned ? 0.7 : 1)))
                }
            }
        }
        emblem(&ctx, c, r * (face.tier >= 1 ? 0.5 : 0.6), StrokeStyle(lineWidth: stroke * (earned ? 1.15 : 1), lineCap: .round, lineJoin: .round), mark)
        if earned, sheen > 0, sheen < 1 {
            var shine = ctx
            shine.clip(to: rim)
            let x = c.x - r * 1.6 + sheen * r * 3.2, band = CGRect(x: x - r * 0.35, y: c.y - r, width: r * 0.7, height: r * 2)
            shine.fill(
                Path(band),
                with: .linearGradient(
                    Gradient(colors: [paper.color.opacity(0), paper.color.opacity(0.45), paper.color.opacity(0)]),
                    startPoint: CGPoint(x: band.minX, y: 0), endPoint: CGPoint(x: band.maxX, y: 0)))
        }
    }

    private func circle(_ c: CGPoint, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)) }

    private func polygon(_ points: [(CGFloat, CGFloat)]) -> Path {
        Path { p in
            p.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
            p.closeSubpath()
        }
    }

    private func rim(_ c: CGPoint, _ r: CGFloat) -> Path {
        guard face.tier >= 2 else { return circle(c, r) }
        let points = face.tier == 2 ? 14.0 : 20, depth = face.tier == 2 ? 0.06 : 0.1
        return polygon((0..<240).map { i in
            let a = Double(i) / 240 * 2 * .pi - .pi / 2, wave = cos(a * points)
            let rr = r * (1 - depth * (face.tier == 2 ? (1 - wave) / 2 : pow((1 - wave) / 2, 0.6)))
            return (c.x + cos(a) * rr, c.y + sin(a) * rr)
        })
    }

    private func emblem(_ ctx: inout GraphicsContext, _ c: CGPoint, _ r: CGFloat, _ pen: StrokeStyle, _ mark: Color) {
        let at = { (x: CGFloat, y: CGFloat) in CGPoint(x: c.x + x * r, y: c.y + y * r) }
        let ink = GraphicsContext.Shading.color(mark)
        func line(_ a: CGPoint, _ b: CGPoint) { ctx.stroke(Path { $0.addLines([a, b]) }, with: ink, style: pen) }
        func dot(_ p: CGPoint, _ size: CGFloat) { ctx.fill(circle(p, r * size), with: ink) }
        switch face.emblem {
        case .first:
            line(at(-0.45, 0.85), at(-0.45, -0.85))
            ctx.fill(
                Path { p in
                    p.move(to: at(-0.45, -0.85))
                    p.addQuadCurve(to: at(0.7, -0.75), control: at(0.1, -0.6))
                    p.addLine(to: at(0.7, -0.05))
                    p.addQuadCurve(to: at(-0.45, -0.15), control: at(0.1, 0.1))
                    p.closeSubpath()
                }, with: ink)
        case .week:
            for i in 0..<7 {
                let a = -Double.pi / 2 + Double(i) * 2 * .pi / 7
                dot(at(cos(a) * 0.72, sin(a) * 0.72), 0.15)
            }
            dot(c, 0.24)
        case .streak:
            ctx.fill(
                Path { p in
                    p.move(to: at(0, 0.95))
                    p.addCurve(to: at(-0.3, -0.35), control1: at(-0.8, 0.9), control2: at(-0.75, 0.05))
                    p.addCurve(to: at(0.05, -0.95), control1: at(-0.25, 0), control2: at(-0.05, 0.05))
                    p.addCurve(to: at(0.6, 0.6), control1: at(0.55, -0.55), control2: at(0.85, 0.2))
                    p.addCurve(to: at(0, 0.95), control1: at(0.45, 0.85), control2: at(0.2, 0.95))
                    p.closeSubpath()
                }, with: ink)
        case .sessions:
            for i in 0..<4 { line(at(-0.6 + CGFloat(i) * 0.4, -0.7), at(-0.6 + CGFloat(i) * 0.4, 0.7)) }
            line(at(-0.85, 0.55), at(0.85, -0.55))
        case .hours:
            ctx.stroke(circle(c, r * 0.85), with: ink, style: pen)
            line(c, at(0, -0.6))
            line(c, at(0.42, 0.2))
        case .distance:
            ctx.stroke(
                Path { p in
                    p.move(to: at(-0.75, 0.85))
                    p.addCurve(to: at(0.7, -0.85), control1: at(0.9, 0.55), control2: at(-0.9, -0.35))
                }, with: ink, style: pen)
            dot(at(0.7, -0.85), 0.14)
            dot(at(-0.75, 0.85), 0.14)
        case .block:
            for (x, y) in [(-0.75, -0.75), (0.06, -0.75), (-0.75, 0.06), (0.06, 0.06)] {
                let p = at(x, y)
                ctx.fill(Path(roundedRect: CGRect(x: p.x, y: p.y, width: r * 0.69, height: r * 0.69), cornerRadius: r * 0.12), with: ink)
            }
        case .best:
            line(at(-0.75, 0.75), at(0.75, 0.75))
            let arrow: [(CGFloat, CGFloat)] = [(0, -0.9), (0.6, -0.2), (0.22, -0.2), (0.22, 0.45), (-0.22, 0.45), (-0.22, -0.2), (-0.6, -0.2)]
            ctx.fill(polygon(arrow.map { (at($0.0, $0.1).x, at($0.0, $0.1).y) }), with: ink)
        case .madeGood:
            ctx.stroke(
                Path { $0.addArc(center: c, radius: r * 0.8, startAngle: .degrees(-63), endAngle: .degrees(225), clockwise: false) }, with: ink, style: pen)
            ctx.stroke(Path { $0.addLines([at(-0.35, 0.02), at(-0.08, 0.3), at(0.4, -0.25)]) }, with: ink, style: pen)
        case .commendation:
            ctx.fill(
                polygon((0..<10).map { i in
                    let a = -Double.pi / 2 + Double(i) * .pi / 5, rr = i % 2 == 0 ? 0.9 : 0.4
                    return (at(cos(a) * rr, 0).x, at(0, sin(a) * rr).y)
                }), with: ink)
        }
    }
}

/// Paper shapes in training's five colours thrown from `origin` as `t` goes from 0 to 1.
struct PaperBurst: View {
    let t: Double
    let count: Int
    var origin = UnitPoint(x: 0.5, y: 0.28)
    @Environment(\.look) private var look

    private struct Shard { let angle, speed, turn, spin, side: Double; let shape, colour: Int }
    private static let shards: [Shard] = {
        var seed: UInt64 = 9
        func random() -> Double {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(seed >> 33) / Double(1 << 31)
        }
        return (0..<60).map { _ in
            Shard(
                angle: -.pi / 2 + (random() - 0.5) * 3.6, speed: 0.35 + random() * 0.65, turn: random() * .pi, spin: (random() - 0.5) * 9,
                side: 6 + random() * 7, shape: Int(random() * 3), colour: Int(random() * 5))
        }
    }()

    var body: some View {
        if t > 0, t < 1, !look.reduceMotion {
            Canvas { ctx, size in
                let from = CGPoint(x: size.width * origin.x, y: size.height * origin.y), reach = min(size.width, size.height) * 0.62
                let out = 1 - pow(1 - t, 3), alpha = t < 0.05 ? t / 0.05 : t > 0.7 ? 1 - (t - 0.7) / 0.3 : 1
                let hues = look.train.hues.map(\.hue.fill.color)
                for s in Self.shards.prefix(count) {
                    var piece = ctx
                    piece.opacity = alpha
                    piece.translateBy(
                        x: from.x + cos(s.angle) * reach * s.speed * out,
                        y: from.y + sin(s.angle) * reach * s.speed * out + reach * 0.55 * t * t * (0.6 + s.speed * 0.4))
                    piece.rotate(by: .radians(s.turn + s.spin * t))
                    let d = s.side
                    let path =
                        switch s.shape {
                        case 0: Path(roundedRect: CGRect(x: -d * 0.75, y: -d * 0.3, width: d * 1.5, height: d * 0.6), cornerRadius: 2)
                        case 1: Path(ellipseIn: CGRect(x: -d * 0.42, y: -d * 0.42, width: d * 0.84, height: d * 0.84))
                        default:
                            Path { p in
                                p.addLines([CGPoint(x: 0, y: -d * 0.6), CGPoint(x: d * 0.55, y: d * 0.45), CGPoint(x: -d * 0.55, y: d * 0.45)])
                                p.closeSubpath()
                            }
                        }
                    piece.fill(path, with: .color(hues[s.colour % hues.count]))
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// A new medal over the whole window: it rises with a burst of rays and a sheen, then its words.
struct AwardMoment: View {
    let id: String
    let detail: String?
    let done: () -> Void
    @Environment(\.look) private var look
    @State private var from = Date()

    static let length = 1.6

    var body: some View {
        let rule = medalRule(id)
        TimelineView(.animation) { time in
            let t = look.reduceMotion ? 1 : min(1, time.date.timeIntervalSince(from) / Self.length)
            let span = { (a: Double, b: Double) in min(1, max(0, (t - a) / (b - a))) }
            let x = span(0, 0.5) - 1, rise = 1 + 2.70158 * x * x * x + 1.70158 * x * x, words = 1 - pow(1 - span(0.45, 0.8), 3)
            ZStack {
                VStack(spacing: Space.s) {
                    Spacer()
                    ZStack {
                        Rays(out: 1 - pow(1 - span(0.05, 0.6), 3), turn: t * 0.35, color: look.train.sun.fill.color)
                        MedalGlyph(face: MedalFace(id: id), size: 176, sheen: span(0.4, 0.95)).scaleEffect(0.4 + 0.6 * rise).opacity(span(0, 0.15))
                    }
                    .frame(height: 280)
                    VStack(spacing: Space.xs) {
                        Text("Medal earned").type(TrainType.eyebrow, hue: look.train.sun.ink.color).textCase(.uppercase)
                        Text(rule?.title ?? id).type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
                        if let detail, detail != rule?.title { Text(detail).type(TypeScale.displayM) }
                        if let rule { Text(rule.rule).type(TypeScale.bodyL, .muted) }
                    }
                    .multilineTextAlignment(.center)
                    .opacity(words)
                    .offset(y: 12 * (1 - words))
                    Spacer()
                    PrimaryButton("Keep going", action: done).opacity(words)
                }
                .padding(Space.gutter)
                PaperBurst(t: t, count: 30, origin: UnitPoint(x: 0.5, y: 0.36))
            }
        }
        .ground(under: .words)
        .onAppear { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
        .accessibilityAddTraits(.isModal)
    }
}

private struct Rays: View {
    let out: Double
    let turn: Double
    let color: Color

    var body: some View {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2), reach = min(size.width, size.height) / 2
            let alpha = 0.22 + 0.4 * sin(.pi * min(1, out * 0.9))
            for i in 0..<16 {
                let a = turn + Double(i) * .pi / 8, width = i % 2 == 0 ? 0.09 : 0.05, near = reach * 0.42
                let far = reach * (0.55 + 0.45 * out) * (i % 2 == 0 ? 1 : 0.8)
                let point = { (a: Double, r: Double) in CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r) }
                ctx.fill(
                    Path { p in
                        p.addLines([point(a - width, near), point(a, far), point(a + width, near)])
                        p.closeSubpath()
                    }, with: .color(color.opacity(out > 0 ? alpha : 0)))
            }
        }
        .accessibilityHidden(true)
    }
}
