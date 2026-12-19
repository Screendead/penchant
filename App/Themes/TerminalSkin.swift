import Kit
import SwiftUI

/// Terminal in the app: the glyph rain behind, the glass over, and the chrome, dial face, moments and transcript
/// `themes-and-design.md` section 7 lists. Chrome and transcript are the still skin's, so widgets and the Watch match.
struct TerminalSkin: Skin {
    private let still = TerminalStill()

    var ambientRates: AmbientRates { AmbientRates(backdrop: 15, veil: 15, dial: 15) }

    func chrome(_ part: SkinPart, pressed: Bool, look: Look, t: TimeInterval) -> AnyView? {
        still.chrome(part, pressed: pressed, look: look, t: t)
    }

    func transcript(_ role: TranscriptRole) -> TranscriptStyle { still.transcript(role) }

    func backdrop(look: Look, t: TimeInterval) -> AnyView? {
        AnyView(GlyphRain(t: t, opacity: look.reduceMotion ? 0.7 : 1))
    }

    func veil(look: Look, t: TimeInterval) -> AnyView? { AnyView(TermGlass(t: t, moving: !look.reduceMotion)) }

    func dialFace(look: Look, t: TimeInterval, diameter: CGFloat, beads: [SkinBead]) -> AnyView? {
        guard !look.reduceMotion else { return still.dialFace(look: look, t: t, diameter: diameter, beads: beads) }
        let period = 60.0
        let turn = t.truncatingRemainder(dividingBy: period) / period
        let beam = -Double.pi / 2 + 2 * .pi * turn
        let hits = beads.map { bead in
            let angle = atan2(Double(bead.center.y), Double(bead.center.x))
            var behind = (beam - angle).truncatingRemainder(dividingBy: 2 * .pi)
            if behind < 0 { behind += 2 * .pi }
            return TerminalScope.Hit(center: bead.center, slot: bead.slot, age: behind / (2 * .pi) * period)
        }
        return AnyView(TerminalScope(diameter: diameter, beam: beam, hits: hits))
    }

    func moment(_ moment: SkinMoment, look: Look, progress: Double) -> AnyView? {
        switch moment {
        case .launch: AnyView(TermBoot(progress: progress))
        case .themeChosen: AnyView(TermPowerOn(progress: progress))
        case .entrySaved: AnyView(TermCommitted(progress: progress))
        }
    }
}

/// The glass over the window: one shader fill.
private struct TermGlass: View {
    let t: TimeInterval
    let moving: Bool
    @Environment(\.displayScale) private var scale

    var body: some View {
        GeometryReader { geo in
            Rectangle().fill(
                ShaderLibrary.termGlass(.float2(geo.size), .float(scale), .float(t), .float(moving ? 1 : 0)))
        }
    }
}

// MARK: The rain

/// Glyph rain from the character ROM (`keep-themes.md` 4.4): columns at random depths, each a drop that steps a
/// whole cell at a time and rests off screen between drops. One fill per glyph.
private struct GlyphRain: View {
    let t: TimeInterval
    let opacity: Double

    var body: some View {
        Canvas { context, size in
            let ground = Gradient(stops: [
                .init(color: TermInk.phosphor.color.opacity(0.075), location: 0),
                .init(color: TermInk.phosphor.color.opacity(0.02), location: 0.5),
                .init(color: TermInk.phosphor.color.opacity(0), location: 1),
            ])
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .radialGradient(
                    ground, center: CGPoint(x: size.width * 0.5, y: size.height * 0.38), startRadius: 0,
                    endRadius: 0.7 * max(size.width, size.height)))

            let columns = min(64, max(3, Int((size.width / 30).rounded())))
            let spread = size.width / CGFloat(columns)
            for col in 0..<columns {
                let h = { (salt: Double) in TermROM.hash(Double(col), salt) }
                let depth = h(1)
                let cell = 9 + 6 * depth
                let pitch = 1.5 * cell
                let x = ((CGFloat(col) + 0.5 + CGFloat(h(2) - 0.5) * 0.6) * spread).rounded()
                let rows = Int(size.height / pitch) + 1
                let trail = 5 + Int(h(3) * 10)
                let speed = 2.5 + 6 * depth * (0.6 + 0.6 * h(4))
                let cycle = Double(rows + trail + 12 + Int(h(5) * 30))
                let head = Int((t * speed + h(6) * cycle).truncatingRemainder(dividingBy: cycle))
                let peak = (0.12 + 0.2 * depth) * opacity
                let dot = cell / 9
                for k in 0...trail {
                    let row = head - k
                    guard row >= 0, row < rows else { continue }
                    let rate = 1.5 + 3 * TermROM.hash(Double(col * 131 + row), 7)
                    let pick = TermROM.hash(Double(col * 977 + row * 31), floor(t * rate))
                    let glyph = TermROM.glyph(pick)
                    let alpha = k == 0 ? min(1, peak * 2.2) : peak * pow(1 - Double(k) / Double(trail + 1), 1.4)
                    let ink = k == 0 ? TermInk.bright.color : TermInk.phosphor.color
                    let origin = CGPoint(x: x - 2.5 * dot, y: CGFloat(row) * pitch)
                    context.fill(
                        glyph.applying(CGAffineTransform(a: dot, b: 0, c: 0, d: dot, tx: origin.x, ty: origin.y)),
                        with: .color(ink.opacity(alpha)))
                }
            }
        }
    }
}

/// 5×7 dot glyphs: 0-9, A-F and katakana. Dots are 0.8 of their pitch, so the grid shows.
enum TermROM {
    static func hash(_ a: Double, _ b: Double) -> Double {
        let v = sin(a * 127.1 + b * 311.7) * 43758.5453
        return v - floor(v)
    }

    /// 62% katakana, 38% hex, chosen by `pick` in 0..<1.
    static func glyph(_ pick: Double) -> Path {
        if pick < 0.62 {
            return kata[min(kata.count - 1, Int(pick / 0.62 * Double(kata.count)))]
        }
        return hex[min(hex.count - 1, Int((pick - 0.62) / 0.38 * Double(hex.count)))]
    }

    private static func path(_ rows: [String]) -> Path {
        var p = Path()
        for (y, line) in rows.enumerated() {
            for (x, ch) in line.enumerated() where ch == "#" {
                p.addRect(CGRect(x: CGFloat(x) + 0.1, y: CGFloat(y) + 0.1, width: 0.8, height: 0.8))
            }
        }
        return p
    }

    static let hex: [Path] = [
        [".###.", "#...#", "#..##", "#.#.#", "##..#", "#...#", ".###."],
        ["..#..", ".##..", "..#..", "..#..", "..#..", "..#..", ".###."],
        [".###.", "#...#", "....#", "...#.", "..#..", ".#...", "#####"],
        ["#####", "...#.", "..#..", "...#.", "....#", "#...#", ".###."],
        ["...#.", "..##.", ".#.#.", "#..#.", "#####", "...#.", "...#."],
        ["#####", "#....", "####.", "....#", "....#", "#...#", ".###."],
        ["..##.", ".#...", "#....", "####.", "#...#", "#...#", ".###."],
        ["#####", "....#", "...#.", "..#..", ".#...", ".#...", ".#..."],
        [".###.", "#...#", "#...#", ".###.", "#...#", "#...#", ".###."],
        [".###.", "#...#", "#...#", ".####", "....#", "...#.", ".##.."],
        [".###.", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
        ["####.", "#...#", "#...#", "####.", "#...#", "#...#", "####."],
        [".###.", "#...#", "#....", "#....", "#....", "#...#", ".###."],
        ["####.", "#...#", "#...#", "#...#", "#...#", "#...#", "####."],
        ["#####", "#....", "#....", "####.", "#....", "#....", "#####"],
        ["#####", "#....", "#....", "####.", "#....", "#....", "#...."],
    ].map(path)

    static let kata: [Path] = [
        ["#####", "....#", "...#.", "..#..", "..#..", ".#...", "#...."],
        ["....#", "...#.", "..##.", ".#.#.", "#..#.", "...#.", "...#."],
        ["..#..", "#####", "#...#", "....#", "...#.", "..#..", ".#..."],
        ["#####", "..#..", "..#..", "..#..", "..#..", "..#..", "#####"],
        ["...#.", "#####", "...#.", "..##.", ".#.#.", "#..#.", "...#."],
        [".#...", "#####", ".#..#", ".#..#", ".#..#", "#...#", "#..#."],
        ["..#..", "#####", "..#..", "#####", "..#..", "..#..", "..#.."],
        [".####", ".#..#", "#...#", "....#", "...#.", "..#..", "##..."],
        [".#...", ".####", "#..#.", "...#.", "...#.", "..#..", ".#..."],
        ["#####", "....#", "....#", "....#", "....#", "....#", "#####"],
        [".#.#.", "#####", ".#.#.", "...#.", "...#.", "..#..", ".#..."],
        ["##...", "....#", "##..#", "....#", "...#.", "..#..", "##..."],
        ["#####", "....#", "...#.", "..#..", ".#.#.", "#...#", "....."],
        [".#...", "#####", ".#..#", ".#.#.", ".#...", ".#...", "..###"],
        ["#...#", "#...#", ".#..#", "....#", "...#.", "..#..", "##..."],
        [".####", ".#..#", "#.#.#", "...#.", "..#..", ".#...", "#...."],
        ["...#.", "###..", "..#..", "#####", "..#..", "..#..", ".#..."],
        ["#.#.#", "#.#.#", "#.#.#", "....#", "...#.", "..#..", "##..."],
        [".###.", ".....", "#####", "..#..", "..#..", ".#...", "#...."],
        ["#....", "#....", "##...", "#.#..", "#..#.", "#....", "#...."],
        ["..#..", "..#..", "#####", "..#..", "..#..", ".#...", "#...."],
        [".....", ".###.", ".....", ".....", ".....", "#####", "....."],
    ].map(path)
}

// MARK: Moments

/// The launch: a boot log types itself, then a scan line wipes it away.
private struct TermBoot: View {
    let progress: Double
    @Environment(\.look) private var look

    static let lines = ["penchant", "[ ok ] journal key", "[ ok ] sealed store", "[ ok ] sync", "[ ok ] dial", "[ ok ] coach", "> _"]

    var body: some View {
        GeometryReader { geo in
            let typed = min(1, progress / 0.75)
            let wipe = max(0, (progress - 0.75) / 0.25)
            let cut = geo.size.height * wipe
            ZStack(alignment: .topLeading) {
                TermInk.tube.color
                VStack(alignment: .leading, spacing: 4) {
                    let count = Int((Double(Self.lines.count) * typed).rounded(.up))
                    ForEach(Array(Self.lines.prefix(count).enumerated()), id: \.offset) { index, line in
                        Text(line).font(look.font(TypeScale.monoM))
                            .foregroundStyle(index == 0 ? TermInk.hot.color : TermInk.phosphor.color)
                    }
                }
                .padding(.top, 120)
                .padding(.leading, 24)
            }
            .mask(alignment: .bottom) { Rectangle().frame(height: max(0, geo.size.height - cut)) }
            .overlay(alignment: .top) {
                if wipe > 0, wipe < 1 {
                    TermInk.hot.color.frame(height: 2).shadow(color: TermInk.phosphor.color, radius: 6).offset(y: cut)
                }
            }
        }
    }
}

/// The theme chosen: dark, a dot grows into a line, and the picture opens from the line under an over-bright wash.
private struct TermPowerOn: View {
    let progress: Double

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let line = min(1, progress / 0.25)
            let open = max(0, (progress - 0.25) / 0.45)
            let wash = max(0, 1 - (progress - 0.25) / 0.75)
            ZStack {
                TermInk.phosphor.color.opacity(0.35 * wash).blendMode(.plusLighter)
                VStack(spacing: 0) {
                    Color.black.frame(height: max(0, h / 2 * (1 - open)))
                    Spacer(minLength: 0)
                    Color.black.frame(height: max(0, h / 2 * (1 - open)))
                }
                if open < 1 {
                    TermInk.hot.color
                        .frame(width: max(4, w * line), height: 2)
                        .shadow(color: TermInk.phosphor.color, radius: 8)
                }
            }
        }
    }
}

/// An entry saved: a commit line at the foot of the window and bits thrown up from the Log button.
private struct TermCommitted: View {
    let progress: Double
    @Environment(\.look) private var look

    var body: some View {
        GeometryReader { geo in
            let fade = progress < 0.8 ? 1 : max(0, (1 - progress) / 0.2)
            let origin = CGPoint(x: geo.size.width - 60, y: geo.size.height - 40)
            ZStack(alignment: .bottomLeading) {
                Canvas { context, _ in
                    for k in 0..<14 {
                        let a = -Double.pi / 2 + (TermROM.hash(Double(k), 3) - 0.5) * 1.6
                        let v = 160 + 260 * TermROM.hash(Double(k), 5)
                        let s = progress * 0.6
                        let p = CGPoint(x: origin.x + cos(a) * v * s, y: origin.y + sin(a) * v * s + 90 * s * s)
                        let bit = TermROM.hash(Double(k), 9) < 0.5 ? "0" : "1"
                        let ink = progress < 0.13 ? TermInk.hot.color : TermInk.phosphor.color
                        context.draw(
                            Text(bit).font(look.font(TypeScale.monoM)).foregroundStyle(ink.opacity(pow(1 - progress, 1.2))), at: p)
                    }
                }
                Text("> entry committed [ ok ]")
                    .font(look.font(TypeScale.monoM))
                    .foregroundStyle(TermInk.bright.color)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(TermInk.tube.color.opacity(0.9))
                    .padding(.leading, Space.gutter)
                    .padding(.bottom, 130)
                    .opacity(fade)
            }
        }
    }
}
