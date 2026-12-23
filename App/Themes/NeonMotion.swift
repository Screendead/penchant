import Kit
import SwiftUI

/// Neon's moving parts from `keep-themes.md` 5.5 and 5.9: the press, the Entry saved laser, the shooting star, the
/// pushed-page VHS swipe, the place-switch scan line and a flow page's turn, a beam crossing from the side the new
/// page comes from. Each is a pure function of its time or progress.
enum NeonHash {
    static func unit(_ a: Double, _ b: Double = 0) -> Double {
        let v = sin(a * 12.9898 + b * 78.233) * 43758.5453
        return v - v.rounded(.down)
    }
}

// MARK: Press

enum NeonPress {
    static let span: TimeInterval = 0.9
    static let flickerEnd: TimeInterval = 0.105

    /// 0-35 ms 0.06, 35-65 ms 0.85, 65-105 ms 0.12, then `1 + 0.9 e^(-6.5(t - 0.105))`, at least the held power while
    /// the finger is down. Under Dim Flashing Lights it stays at 1.
    static func power(_ part: SkinPart, _ phase: SkinPressPhase, _ look: Look) -> Double {
        let t = phase.sinceDown
        guard t.isFinite, t >= 0, !look.dimFlashingLights else { return 1 }
        if t < 0.035 { return 0.06 }
        if t < 0.065 { return 0.85 }
        if t < flickerEnd { return 0.12 }
        let curve = 1 + 0.9 * exp(-6.5 * (t - flickerEnd))
        return phase.held ? max(curve, NeonParts.heldPower(part)) : curve
    }

    static func darkBeat(_ power: Double) -> Double { power < 0.5 ? 0.55 * (1 - 2 * power) : 0 }

    static func dip(_ t: TimeInterval) -> Double {
        guard t.isFinite, t >= 0, t < 0.3 else { return 1 }
        return 1 - 0.03 * sin(.pi * t / 0.3)
    }

    static func bloom(_ t: TimeInterval) -> Double {
        let k = (t - flickerEnd) / 0.55
        guard k.isFinite, k > 0, k < 1 else { return 1 }
        return 1 + 0.16 * sin(.pi * k) * (1 - k)
    }

    /// Sparks fly from these, never from rows, chips or the bar.
    static func sparks(_ part: SkinPart) -> Bool {
        switch part {
        case .primaryButton, .roundButton, .logButton, .quietButton, .undoBar: true
        default: false
        }
    }
}

/// The real control through a press: the dark beats veil it in `bg`, and it dips.
struct NeonPressWrap: View {
    let part: SkinPart
    let phase: SkinPressPhase
    let look: Look
    let content: AnyView

    var body: some View {
        let power = NeonPress.power(part, phase, look)
        let veil = part == .quietButton ? AnyShape(Rectangle()) : NeonParts.outline(part, look: look)?.shape ?? AnyShape(Rectangle())
        content
            .overlay { veil.fill(look.palette.bg.color).opacity(NeonPress.darkBeat(power)) }
            .scaleEffect(NeonPress.dip(phase.sinceDown))
    }
}

/// Over a pressed part: the flash and bloom above power 1, the chromatic streak and the sparks.
struct NeonPressLayer: View {
    let part: SkinPart
    let phase: SkinPressPhase
    let look: Look
    let outline: (shape: AnyShape, ink: NeonTubeInk, width: CGFloat)

    static let pad: CGFloat = 80

    var body: some View {
        let t = phase.sinceDown
        let shown = phase.held ? NeonParts.heldPower(part) : 1
        let flash = min(1, max(0, NeonPress.power(part, phase, look) - shown))
        ZStack {
            if flash > 0 {
                ZStack {
                    outline.shape.stroke(outline.ink.style, lineWidth: 3 * outline.width)
                        .blur(radius: (6 + 2 * outline.width) * (1 + 4 * (NeonPress.bloom(t) - 1)))
                    outline.shape.stroke(Color.white, lineWidth: 0.7 * outline.width).opacity(0.6)
                }
                .opacity(flash)
                .blendMode(.plusLighter)
            }
            Canvas { context, size in
                let rect = CGRect(x: Self.pad, y: Self.pad, width: size.width - 2 * Self.pad, height: size.height - 2 * Self.pad)
                let path = outline.shape.path(in: rect)
                let touch = NeonOutlinePath.nearest(path, to: CGPoint(x: rect.midX, y: rect.maxY))
                context.blendMode = .plusLighter
                if part != .quietButton {
                    NeonStreak.draw(&context, path: path, from: touch.fraction, k: (t - NeonPress.flickerEnd) / 0.36)
                }
                if NeonPress.sparks(part) {
                    NeonSparks.draw(&context, origin: touch.point, outward: .pi / 2, tau: t - NeonPress.flickerEnd, seed: 7)
                }
            }
            .padding(-Self.pad)
        }
    }
}

enum NeonOutlinePath {
    static func point(_ path: Path, at fraction: Double) -> CGPoint {
        let f = fraction - fraction.rounded(.down)
        return path.trimmedPath(from: f, to: min(1, f + 0.0005)).currentPoint ?? .zero
    }

    /// The point of `path` nearest `target`, of 64 sampled.
    static func nearest(_ path: Path, to target: CGPoint) -> (fraction: Double, point: CGPoint) {
        var best = (fraction: 0.0, point: point(path, at: 0))
        var bestDistance = Double.infinity
        for i in 0..<64 {
            let f = Double(i) / 64
            let p = point(path, at: f)
            let d = hypot(p.x - target.x, p.y - target.y)
            if d < bestDistance {
                bestDistance = d
                best = (f, p)
            }
        }
        return best
    }

    /// The stretch of a closed path from `a` to `b` (fractions, `a` < `b`), across its start if need be.
    static func stretch(_ path: Path, _ a: Double, _ b: Double) -> Path {
        let lo = a - a.rounded(.down)
        let hi = lo + (b - a)
        if hi <= 1 { return path.trimmedPath(from: lo, to: hi) }
        var joined = path.trimmedPath(from: lo, to: 1)
        joined.addPath(path.trimmedPath(from: 0, to: hi - 1))
        return joined
    }
}

/// Two heads run from the touch round the outline until they meet, in red, green and blue copies offset ±(1.6, 0.6),
/// with a white tip, fading over the last 40%.
enum NeonStreak {
    static let guns: [(Color, CGSize)] = [
        (Color(red: 1, green: 0x1E / 255, blue: 0x3C / 255), CGSize(width: 1.6, height: 0.6)),
        (Color(red: 0x2B / 255, green: 1, blue: 0x7A / 255), .zero),
        (Color(red: 0x3A / 255, green: 0x5B / 255, blue: 1), CGSize(width: -1.6, height: -0.6)),
    ]

    static func draw(_ context: inout GraphicsContext, path: Path, from start: Double, k: Double) {
        guard k.isFinite, k > 0, k < 1 else { return }
        let travel = 1 - (1 - k) * (1 - k)
        let fade = k < 0.6 ? 1 : 1 - (k - 0.6) / 0.4
        let tail = min(0.16, 0.5 * travel)
        for direction in [1.0, -1.0] {
            let head = start + direction * 0.5 * travel
            for segment in 0..<4 {
                let near = head - direction * tail * Double(segment) / 4
                let far = head - direction * tail * Double(segment + 1) / 4
                let piece = NeonOutlinePath.stretch(path, min(near, far), max(near, far))
                let alpha = fade * (1 - Double(segment) / 4)
                for (ink, offset) in guns {
                    var shifted = context
                    shifted.translateBy(x: offset.width, y: offset.height)
                    shifted.stroke(piece, with: .color(ink.opacity(alpha)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                }
            }
            let tip = NeonOutlinePath.point(path, at: head)
            context.fill(
                Path(ellipseIn: CGRect(x: tip.x - 7, y: tip.y - 7, width: 14, height: 14)),
                with: .radialGradient(
                    Gradient(colors: [.white.opacity(0.9 * fade), .white.opacity(0)]), center: tip, startRadius: 0,
                    endRadius: 7))
        }
    }
}

/// 12 sparks fanned ±0.55π about `outward`: 160-460 pt/s, 0-40 ms late, 0.25-0.55 s of life, drag 5, gravity 260,
/// pink, cyan and white in turn, each with a trail of `14(1 - k)` pt.
enum NeonSparks {
    static func draw(_ context: inout GraphicsContext, origin: CGPoint, outward: Double, tau: TimeInterval, seed: Double) {
        guard tau.isFinite, tau > 0, tau < 0.6 else { return }
        let inks = [NeonInk.pink.color, NeonInk.cyan.color, Color.white]
        for i in 0..<12 {
            let n = Double(i)
            let angle = outward + (NeonHash.unit(n, seed) - 0.5) * 1.1 * .pi
            let speed = 160 + 300 * NeonHash.unit(n + 0.31, seed)
            let delay = 0.04 * NeonHash.unit(n + 0.57, seed)
            let life = 0.25 + 0.3 * NeonHash.unit(n + 0.83, seed)
            let age = tau - delay
            guard age > 0, age < life else { continue }
            let k = age / life
            let drag = exp(-5 * age)
            let vx = speed * cos(angle), vy = speed * sin(angle)
            let x = origin.x + vx * (1 - drag) / 5
            let y = origin.y + vy * (1 - drag) / 5 + 130 * age * age
            let nowX = vx * drag, nowY = vy * drag + 260 * age
            let length = max(hypot(nowX, nowY), 1)
            let trail = 14 * (1 - k)
            var streak = Path()
            streak.move(to: CGPoint(x: x, y: y))
            streak.addLine(to: CGPoint(x: x - nowX / length * trail, y: y - nowY / length * trail))
            let ink = inks[i % 3].opacity(1 - k)
            context.stroke(streak, with: .color(ink), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
            let r = 2.25 * (1 - 0.5 * k)
            context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(ink))
        }
    }
}

// MARK: Entry saved

/// A laser from the Log button to the nearest point of the dial's ring (fires at 6%, hits at 36%), then the ring
/// flares and sparks fly from the hit; with no dial the flare rings the Log button.
struct NeonLaser: View {
    let progress: Double
    let source: CGRect?
    let ring: CGRect?
    let dim: Bool

    var body: some View {
        Canvas { context, _ in
            let p = progress
            context.blendMode = .plusLighter
            let flareCentre: CGPoint
            let flareRadius: CGFloat
            var hit: CGPoint?
            var outward = -Double.pi / 2
            if let ring {
                flareCentre = CGPoint(x: ring.midX, y: ring.midY)
                flareRadius = ring.width * 134 / 320
            } else if let source {
                flareCentre = CGPoint(x: source.midX, y: source.midY)
                flareRadius = source.width / 2 + 7
            } else {
                return
            }
            if let source, ring != nil {
                let from = CGPoint(x: source.midX, y: source.midY)
                let dx = from.x - flareCentre.x, dy = from.y - flareCentre.y
                let length = max(hypot(dx, dy), 1)
                let to = CGPoint(x: flareCentre.x + dx / length * flareRadius, y: flareCentre.y + dy / length * flareRadius)
                outward = atan2(dy, dx)
                hit = to
                let head = min(1, max(0, (p - 0.06) / 0.3))
                let tail = min(1, max(0, (p - 0.36) / 0.25))
                if head > tail {
                    var beam = Path()
                    beam.move(to: lerp(from, to, tail))
                    beam.addLine(to: lerp(from, to, head))
                    var glow = context
                    glow.addFilter(.blur(radius: 5))
                    glow.stroke(beam, with: .color(NeonInk.pink.color), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    context.stroke(beam, with: .color(NeonInk.pink.color), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
                    context.stroke(beam, with: .color(.white.opacity(0.85)), style: StrokeStyle(lineWidth: 1, lineCap: .round))
                }
            }
            let f = (p - 0.36) / 0.64
            guard f > 0, f < 1 else { return }
            let fade = (1 - f) * (1 - f)
            let r = flareRadius * (1 + 0.12 * f)
            let circle = Path(ellipseIn: CGRect(x: flareCentre.x - r, y: flareCentre.y - r, width: 2 * r, height: 2 * r))
            var glow = context
            glow.addFilter(.blur(radius: 8))
            glow.stroke(circle, with: .color(NeonInk.cyan.color.opacity((dim ? 0.35 : 0.9) * fade)), lineWidth: 8)
            if !dim {
                context.stroke(circle, with: .color(.white.opacity(0.7 * fade)), lineWidth: 1.4)
            }
            if let hit {
                NeonSparks.draw(&context, origin: hit, outward: outward, tau: (p - 0.36) * 0.95, seed: 3)
            }
        }
    }

    private func lerp(_ a: CGPoint, _ b: CGPoint, _ k: Double) -> CGPoint {
        CGPoint(x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k)
    }
}

// MARK: Shooting star

/// In about half of each 9 s window a 0.7 s streak of 6 segments crosses the upper sky at α `sin(πp)`. Its colour
/// stays under `NeonGround.hairlineCeiling`, so text over it keeps its contrast. None at t 0.
struct NeonShootingStar: View {
    let t: TimeInterval

    static let ink = Color(.sRGB, red: 0.5, green: 0.27, blue: 0.58)

    static func streak(at t: TimeInterval) -> (window: Double, p: Double)? {
        let window = (t / 9).rounded(.down)
        guard t > 0, NeonHash.unit(window, 1) < 0.5 else { return nil }
        let start = 0.5 + NeonHash.unit(window, 2) * 7.5
        let local = t - window * 9 - start
        guard local >= 0, local < 0.7 else { return nil }
        return (window, local / 0.7)
    }

    var body: some View {
        Canvas { context, size in
            guard let streak = Self.streak(at: t) else { return }
            let x0 = size.width * (0.35 + 0.55 * NeonHash.unit(streak.window, 3))
            let y0 = size.height * (0.05 + 0.22 * NeonHash.unit(streak.window, 4))
            let angle = Double.pi * (0.86 + 0.06 * NeonHash.unit(streak.window, 5))
            let travel = 0.45 * size.width * streak.p
            let dx = cos(angle), dy = -sin(angle)
            let alpha = sin(.pi * streak.p)
            context.blendMode = .plusLighter
            for i in 0..<6 {
                let near = travel - Double(i) * 14
                let far = near - 14
                guard near > 0 else { continue }
                var segment = Path()
                segment.move(to: CGPoint(x: x0 + dx * near, y: y0 - dy * near))
                segment.addLine(to: CGPoint(x: x0 + dx * max(far, 0), y: y0 - dy * max(far, 0)))
                context.stroke(
                    segment, with: .color(Self.ink.opacity(alpha * (1 - Double(i) / 6))),
                    style: StrokeStyle(lineWidth: 1.4 - 0.15 * Double(i), lineCap: .round))
            }
        }
    }
}

// MARK: Transitions

extension EnvironmentValues {
    /// Set by Neon's transition stills so a frame drawn at a fixed `ambientTime` keeps its progress.
    @Entry var neonTransitionStill = false
}

/// A transition plays from the wall clock, not `t`; a render that fixes `ambientTime` would catch a page mid-swipe, so
/// there it holds at the end unless a still asks for its frame.
private struct NeonTransitionProgress {
    let progress: Double
    let fixed: TimeInterval?
    let still: Bool

    var value: Double { fixed != nil && !still ? 1 : progress }
}

enum NeonTransition {
    static func eased(_ k: Double) -> Double { k < 0.5 ? 4 * k * k * k : 1 - pow(-2 * k + 2, 3) / 2 }

    static func scanY(_ k: Double, height: CGFloat) -> CGFloat { height * (0.7 * k + 0.3 * (0.5 - 0.5 * cos(.pi * k))) }

    /// The VHS edge's x for one band at `progress`: bands of 6-40 pt jittering ±30 pt, three slipping ±26 pt.
    static func edges(width: CGFloat, height: CGFloat, progress: Double) -> [(y: CGFloat, h: CGFloat, x: CGFloat)] {
        let e = eased(progress)
        let calm = sin(.pi * e)
        let frame = (progress * 30).rounded(.down)
        var bands: [(CGFloat, CGFloat, CGFloat)] = []
        var y: CGFloat = 0
        var i = 0.0
        while y < height {
            let h = 6 + 34 * NeonHash.unit(i, 11)
            let jitter = (NeonHash.unit(i, frame) - 0.5) * 60 * calm
            let slip = NeonHash.unit(i, 13) < 0.08 ? (NeonHash.unit(i, frame + 0.5) < 0.5 ? -26 : 26) * calm : 0
            bands.append((y, h, width * (1 - e) + jitter + slip))
            y += h
            i += 1
        }
        return bands
    }
}

struct NeonTransitionWrap: View {
    let transition: SkinTransition
    let progress: Double
    let content: AnyView
    @Environment(\.ambientTime) private var fixed
    @Environment(\.neonTransitionStill) private var still

    var body: some View {
        let k = NeonTransitionProgress(progress: progress, fixed: fixed, still: still).value
        content.mask {
            Canvas { context, size in
                let pad = Self.reach
                let all = CGRect(origin: .zero, size: size)
                guard k < 1, transition == .pagePushed || transition == .pagePopped else {
                    context.fill(Path(all), with: .color(.black))
                    return
                }
                let inner = CGSize(width: size.width - 2 * pad, height: size.height - 2 * pad)
                for band in NeonTransition.edges(width: inner.width, height: inner.height, progress: k) {
                    let x = max(0, band.x)
                    let top = band.y == 0 ? -pad : band.y
                    let bottom = band.y + band.h >= inner.height ? inner.height + pad : band.y + band.h
                    context.fill(
                        Path(CGRect(x: pad + x, y: pad + top, width: size.width - pad - x, height: bottom - top)),
                        with: .color(.black))
                }
            }
            .padding(-Self.reach)
            // A pop is the push's swipe mirrored: the page comes back from the leading edge.
            .scaleEffect(x: transition == .pagePopped ? -1 : 1)
        }
    }

    /// The ground behind a page reaches under the safe areas, past the page's frame; the mask must cover it.
    static let reach: CGFloat = 160
}

/// The VHS swipe's fringe, tape noise and the darkening of the page it covers; the scan line's beam.
struct NeonTransitionLayer: View {
    let transition: SkinTransition
    let progress: Double
    @Environment(\.look) private var look
    @Environment(\.ambientTime) private var fixed
    @Environment(\.neonTransitionStill) private var still

    var body: some View {
        let k = NeonTransitionProgress(progress: progress, fixed: fixed, still: still).value
        Canvas { context, size in
            guard k < 1 else { return }
            switch transition {
            case .pagePushed, .pagePopped:
                let bands = NeonTransition.edges(width: size.width, height: size.height, progress: k)
                let e = NeonTransition.eased(k)
                for band in bands {
                    context.fill(Path(CGRect(x: 0, y: band.y, width: max(0, band.x), height: band.h)), with: .color(.black.opacity(0.4 * e)))
                }
                var lit = context
                lit.blendMode = .plusLighter
                for band in bands {
                    lit.fill(Path(CGRect(x: band.x - 8, y: band.y, width: 3, height: band.h)), with: .color(Color(red: 1, green: 0x20 / 255, blue: 0x40 / 255).opacity(0.55)))
                    lit.fill(Path(CGRect(x: band.x + 5, y: band.y, width: 3, height: band.h)), with: .color(NeonInk.cyan.color.opacity(0.55)))
                }
                let frame = (k * 30).rounded(.down)
                let calm = sin(.pi * k)
                for i in 0..<14 {
                    let n = Double(i)
                    let w = 20 + 60 * NeonHash.unit(n, frame + 21)
                    let x = NeonHash.unit(n, frame + 22) * size.width
                    let y = NeonHash.unit(n, frame + 23) * size.height
                    lit.fill(Path(CGRect(x: x, y: y, width: w, height: 1.5)), with: .color(.white.opacity(0.5 * calm)))
                }
            case .placeSwitched:
                let y = NeonTransition.scanY(k, height: size.height)
                context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: size.height - y)), with: .color(look.palette.bg.color))
                let fade = k < 0.85 ? 1 : (1 - k) / 0.15
                var beam = Path()
                beam.move(to: CGPoint(x: 0, y: y))
                beam.addLine(to: CGPoint(x: size.width, y: y))
                var glow = context
                glow.blendMode = .plusLighter
                glow.addFilter(.blur(radius: 6))
                glow.stroke(beam, with: .color(NeonInk.pink.color.opacity(0.9 * fade)), lineWidth: 8)
                var core = context
                core.blendMode = .plusLighter
                core.stroke(beam, with: .color(.white.opacity(0.8 * fade)), lineWidth: 1.2)
            case .pageTurned, .pageTurnedBack:
                let x = size.width * (1 - NeonTransition.eased(k))
                context.fill(Path(CGRect(x: 0, y: 0, width: x, height: size.height)), with: .color(look.palette.bg.color))
                let fade = k < 0.85 ? 1 : (1 - k) / 0.15
                var beam = Path()
                beam.move(to: CGPoint(x: x, y: 0))
                beam.addLine(to: CGPoint(x: x, y: size.height))
                var glow = context
                glow.blendMode = .plusLighter
                glow.addFilter(.blur(radius: 6))
                glow.stroke(beam, with: .color(NeonInk.cyan.color.opacity(0.9 * fade)), lineWidth: 8)
                var core = context
                core.blendMode = .plusLighter
                core.stroke(beam, with: .color(.white.opacity(0.8 * fade)), lineWidth: 1.2)
            }
        }
        // Going back is the same picture mirrored: the page returns from the leading edge.
        .scaleEffect(x: transition == .pagePopped || transition == .pageTurnedBack ? -1 : 1)
    }
}
