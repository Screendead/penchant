import Kit
import SwiftUI

/// Terminal in the app: the glyph rain behind, the glass over, and the chrome, dial face, moments and transcript
/// `themes-and-design.md` section 7 lists. Chrome and transcript are the still skin's, so widgets and the Watch match.
struct TerminalSkin: Skin, TranscriptMarks {
    private let still = TerminalStill()

    var ambientRates: AmbientRates { AmbientRates(backdrop: 15, veil: 15, dial: 15) }

    func chrome(_ part: SkinPart, pressed: Bool, look: Look) -> AnyView? { still.chrome(part, pressed: pressed, look: look) }

    /// At 4 fps, so the cursor's half-second blink lands within a quarter second.
    func chromeRate(_ part: SkinPart) -> Double { part == .primaryButton ? 4 : 0 }

    func chromeMotion(_ part: SkinPart, look: Look, t: TimeInterval) -> AnyView? {
        look.reduceMotion || look.dimFlashingLights || TerminalArt.cursorOn(t) ? AnyView(TermCursor()) : nil
    }

    func drawsEdge(_ part: SkinPart) -> Bool { still.drawsEdge(part) }

    func card(_ card: SkinCard, look: Look) -> AnyView? { still.card(card, look: look) }

    func tallCard(_ card: SkinCard, look: Look) -> AnyView? { still.tallCard(card, look: look) }

    var drawsCardEdge: Bool { true }

    func transcript(_ role: TranscriptRole) -> TranscriptStyle { still.transcript(role) }

    var session: Bool { true }

    func spinner(look: Look) -> (frames: [String], ms: Int) { still.spinner(look: look) }

    func statusTag(_ status: TranscriptStatus, look: Look) -> (text: String, color: Color)? {
        still.statusTag(status, look: look)
    }

    func heading(_ words: String, closes: Bool) -> Text? { still.heading(words, closes: closes) }

    func placeWords(_ name: String, index: Int, on: Bool) -> String? { still.placeWords(name, index: index, on: on) }

    func meter(_ meter: SkinMeter, look: Look) -> AnyView? { still.meter(meter, look: look) }

    func headingGlow(_ style: TypeStyle, look: Look) -> [SkinShadow] { still.headingGlow(style, look: look) }

    func chartLook(look: Look) -> ChartLook { still.chartLook(look: look) }

    func pressSpan(_ part: SkinPart, look: Look) -> TimeInterval { TermPress.kind(part) == .none ? 0 : TermPress.span }

    func press(_ part: SkinPart, phase: SkinPressPhase, look: Look) -> AnyView? {
        let kind = TermPress.kind(part)
        guard kind != .none, phase.sinceDown < TermPress.span + 2 else { return nil }
        return AnyView(TermPressLayer(kind: kind, phase: phase, calm: look.dimFlashingLights))
    }

    func wrapsPress(_ part: SkinPart) -> Bool { TermPress.kind(part) == .control }

    func pressHaptic(_ part: SkinPart) -> Haptic? { TermPress.kind(part) == .none ? nil : .terminalPress }

    func pressWrap(_ part: SkinPart, phase: SkinPressPhase, look: Look, content: AnyView) -> AnyView {
        let amount = look.dimFlashingLights ? 0 : TermPress.tear(phase)
        let seed = floor(phase.sinceDown.isFinite ? phase.sinceDown * 30 : 0)
        let jump = ((TermROM.hash(seed, 13) - 0.5) * 6 * amount).rounded()
        return AnyView(
            content
                .visualEffect { view, geo in
                    view.layerEffect(
                        ShaderLibrary.termTear(.float2(geo.size), .float(amount), .float(seed)),
                        maxSampleOffset: CGSize(width: 40, height: 0), isEnabled: amount > 0)
                }
                .offset(x: jump))
    }

    func backdrop(look: Look, t: TimeInterval, under: SkinGroundKind) -> AnyView? {
        AnyView(ShaderFill(t: t) { ShaderLibrary.termRain($0, $2, .float(look.reduceMotion ? 0.7 : 1)) })
    }

    func veil(look: Look, t: TimeInterval) -> AnyView? { AnyView(ShaderFill(t: t) { ShaderLibrary.termGlass($0, $1, $2, .float(look.reduceMotion ? 0 : 1)) }) }

    func dialRest(look: Look, diameter: CGFloat) -> AnyView? { still.dialRest(look: look, diameter: diameter) }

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

    func momentSpan(_ moment: SkinMoment) -> TimeInterval {
        switch moment {
        case .launch: 0.96
        case .themeChosen: 1.4
        case .entrySaved: 1.7
        }
    }

    func moment(_ moment: SkinMoment, look: Look, progress: Double, anchors: SkinAnchors, leaving: Image?) -> AnyView? {
        switch moment {
        case .launch: AnyView(TermBoot(progress: progress))
        case .themeChosen: AnyView(TermPowerCycle(progress: progress, leaving: leaving))
        case .entrySaved: AnyView(TermCommitted(progress: progress, from: anchors[.logButton]))
        }
    }

    func transitionSpan(_ transition: SkinTransition, look: Look) -> TimeInterval {
        switch transition {
        case .pagePushed: 0.24
        case .pagePopped: 0.2
        case .placeSwitched: 0.2
        case .pageTurned, .pageTurnedBack: 0.36
        }
    }

    func transition(_ transition: SkinTransition, look: Look, progress: Double, leaving: Image?) -> AnyView? {
        AnyView(TermTransition(transition: transition, progress: progress, calm: look.dimFlashingLights, leaving: leaving))
    }

    func notice(_ look: Look) -> (ground: RGBA, ink: RGBA) { still.notice(look) }

    var cardArrivalSpan: TimeInterval { 0.24 }

    func cardArriving(_ card: SkinCard, look: Look, progress: Double) -> AnyView? { AnyView(TermTrace(progress: progress)) }
}

// MARK: Press

enum TermPress {
    enum Kind { case none, control, small, pane }

    /// Covers the longest particle life after a quick tap.
    static let span: TimeInterval = 0.9

    static func kind(_ part: SkinPart) -> Kind {
        switch part {
        case .primaryButton, .secondButton, .quietButton, .logButton: .control
        case .roundButton, .glyph, .chip, .chipOn, .segment, .segmentOn, .place, .placeOn: .small
        case .choiceRow, .linkRow, .card, .undoBar: .pane
        case .field, .bar: .none
        }
    }

    /// The tear's strength by 60 fps frame since the press: full on 3-6, 0.45 on odd 7-10, 0.3 on 12-13, 0.15 on 16.
    static func tear(_ phase: SkinPressPhase) -> Double {
        guard phase.sinceDown.isFinite else { return 0 }
        let frame = Int(phase.sinceDown * 60)
        switch frame {
        case 3...6: return 1
        case 7...10: return frame % 2 == 1 ? 0.45 : 0
        case 12, 13: return 0.3
        case 16: return 0.15
        default: return 0
        }
    }
}

/// What plays over a pressed part: glyph particles thrown off its edge and, on panes and rows, the refresh scan.
/// `calm` (Dim Flashing Lights) keeps the particles lit to the end of their fade and holds each glyph.
private struct TermPressLayer: View {
    let kind: TermPress.Kind
    let phase: SkinPressPhase
    let calm: Bool

    var body: some View {
        Canvas { context, size in
            let t = phase.sinceDown
            guard t.isFinite else { return }
            if kind == .pane { scan(&context, size, t) }
            particles(&context, size, t)
        }
    }

    private func scan(_ context: inout GraphicsContext, _ size: CGSize, _ t: TimeInterval) {
        let span = 0.22
        guard t < span else { return }
        let u = t / span
        let ease = u * u
        let strength = calm ? 0.5 : 1.0
        let frame = CGRect(origin: .zero, size: size).insetBy(dx: 0.75, dy: 0.75)
        context.stroke(Path(frame), with: .color(TermInk.hot.color.opacity(0.7 * strength * (1 - u))), lineWidth: 1.5)
        let y = size.height * ease
        context.fill(
            Path(CGRect(x: 0, y: max(0, y - 12), width: size.width, height: min(12, y))),
            with: .color(TermInk.phosphor.color.opacity(0.12 * strength)))
        context.fill(Path(CGRect(x: 0, y: y - 1, width: size.width, height: 2)), with: .color(TermInk.hot.color.opacity(0.6 * strength)))
    }

    private func particles(_ context: inout GraphicsContext, _ size: CGSize, _ t: TimeInterval) {
        let count: Int
        switch kind {
        case .small: count = 8
        case .pane: count = 12
        default: count = min(36, max(14, Int(2 * (size.width + size.height) / 12)))
        }
        let frame = Int(t * 60)
        for k in 0..<count {
            let h = { (salt: Double) in TermROM.hash(Double(k), salt) }
            let life = 0.4 + 0.55 * h(1)
            guard t < life else { continue }
            let u = t / life
            if !calm, u > 0.55, TermROM.hash(Double(k * 61 + frame), 2) < 0.35 { continue }
            let along = h(3) * 2 * (size.width + size.height)
            let (start, normal) = Self.edge(along, size)
            let spread = (h(4) - 0.5) * 1.4
            let angle = atan2(normal.y, normal.x) + spread
            let speed = (h(5) < 0.3 ? 60 : 110 + 300 * h(6))
            let drag = 3.4
            let travel = speed / drag * (1 - exp(-drag * t))
            let p = CGPoint(
                x: start.x + cos(angle) * travel,
                y: start.y + sin(angle) * travel + 45 * t * t)
            let every = 4 + Int(h(7) * 4)
            let turn = calm ? 0 : frame / every
            let glyph = Self.glyph(TermROM.hash(Double(k * 13 + turn), 8))
            let side = 8 + 6 * h(9)
            let dot = side / 7
            let ink = t < 0.08 ? TermInk.hot.color : TermInk.phosphor.color.opacity(pow(1 - u, 1.2))
            context.fill(
                glyph.applying(CGAffineTransform(a: dot, b: 0, c: 0, d: dot, tx: p.x - 2.5 * dot, ty: p.y - 3.5 * dot)),
                with: .color(ink))
        }
    }

    /// A point `along` the perimeter, clockwise from the top left, and the outward normal there.
    private static func edge(_ along: Double, _ size: CGSize) -> (CGPoint, CGPoint) {
        let w = size.width
        let h = size.height
        if along < w { return (CGPoint(x: along, y: 0), CGPoint(x: 0, y: -1)) }
        if along < w + h { return (CGPoint(x: w, y: along - w), CGPoint(x: 1, y: 0)) }
        if along < 2 * w + h { return (CGPoint(x: 2 * w + h - along, y: h), CGPoint(x: 0, y: 1)) }
        return (CGPoint(x: 0, y: 2 * (w + h) - along), CGPoint(x: -1, y: 0))
    }

    /// 45% binary, 25% hex, 30% katakana.
    private static func glyph(_ pick: Double) -> Path {
        if pick < 0.45 { return TermROM.hex[pick < 0.225 ? 0 : 1] }
        if pick < 0.7 { return TermROM.hex[min(15, Int((pick - 0.45) / 0.25 * 16))] }
        return TermROM.kata[min(TermROM.kata.count - 1, Int((pick - 0.7) / 0.3 * Double(TermROM.kata.count)))]
    }
}

// MARK: Transitions

/// A card's frame written round it by a cursor, from the top left.
private struct TermTrace: View {
    let progress: Double

    var body: some View {
        Canvas { context, size in
            let frame = Path(CGRect(origin: .zero, size: size).insetBy(dx: 0.5, dy: 0.5))
            let drawn = frame.trimmedPath(from: 0, to: max(0.001, 1 - (1 - progress) * (1 - progress)))
            context.stroke(drawn, with: .color(TermInk.phosphor.color.opacity(0.7)), lineWidth: 1)
            if let head = drawn.currentPoint {
                context.fill(Path(CGRect(x: head.x - 3, y: head.y - 5, width: 6, height: 10)), with: .color(TermInk.hot.color))
            }
        }
    }
}

/// A page typed in from the top behind a block cursor, over the one being left; a flow's page led in by a hot scan edge
/// shedding characters; a place cut to the next with a torn frame of the old one between, then one scan down the tube.
private struct TermTransition: View {
    let transition: SkinTransition
    let progress: Double
    let calm: Bool
    let leaving: Image?

    static let line: CGFloat = 18

    var body: some View {
        Canvas { context, size in
            let k = progress
            guard k < 1 else { return }
            switch transition {
            case .pagePushed: typed(&context, size, k)
            case .pagePopped:
                if let leaving {
                    var old = context
                    let y = size.height * Curves.enter.value(at: k)
                    old.clip(to: Path(CGRect(x: 0, y: y, width: size.width, height: size.height - y)))
                    old.draw(leaving, at: .zero, anchor: .topLeading)
                }
                scan(&context, size, k)
            case .pageTurned, .pageTurnedBack: seam(&context, size, k)
            case .placeSwitched:
                if let leaving, k < 0.45 { torn(context, size, k, leaving) }
                if k < 0.3, !calm { tear(&context, size, k) }
                scan(&context, size, k)
            }
        }
        .scaleEffect(x: transition == .pageTurnedBack ? -1 : 1)
    }

    private func typed(_ context: inout GraphicsContext, _ size: CGSize, _ k: Double) {
        let at = k * size.height / Self.line
        let row = at.rounded(.down) * Self.line
        let x = (at - at.rounded(.down)) * size.width
        let below = Path(CGRect(x: 0, y: row + Self.line, width: size.width, height: size.height))
        context.fill(below, with: .color(TermInk.tube.color))
        if let leaving {
            var old = context
            old.clip(to: below)
            old.opacity = 0.6
            old.draw(leaving, at: .zero, anchor: .topLeading)
        }
        context.fill(Path(CGRect(x: x, y: row, width: size.width - x, height: Self.line)), with: .color(TermInk.tube.color))
        let block = CGRect(x: x, y: row + 2, width: 0.55 * Self.line, height: 14)
        context.fill(Path(block.insetBy(dx: -3, dy: -3)), with: .color(TermInk.phosphor.color.opacity(0.25)))
        context.fill(Path(block), with: .color(TermInk.hot.color))
        context.fill(Path(CGRect(x: 0, y: row + 1, width: x, height: Self.line - 2)), with: .color(TermInk.phosphor.color.opacity(0.10)))
    }

    /// The old place whole for a frame or two, then a few bands of it thrown sideways.
    private func torn(_ context: GraphicsContext, _ size: CGSize, _ k: Double, _ leaving: Image) {
        guard k >= 0.18 else { return context.draw(leaving, at: .zero, anchor: .topLeading) }
        for i in 0..<5 {
            let n = Double(i)
            let x = (TermROM.hash(n, 41) - 0.5) * 70
            var band = context
            band.clip(to: Path(CGRect(x: x, y: TermROM.hash(n, 43) * size.height, width: size.width, height: 6 + 50 * TermROM.hash(n, 45))))
            band.draw(leaving, at: CGPoint(x: x, y: 0), anchor: .topLeading)
        }
    }

    private func scan(_ context: inout GraphicsContext, _ size: CGSize, _ k: Double) {
        let y = size.height * Curves.enter.value(at: k)
        let fade = 1 - k * k
        context.fill(
            Path(CGRect(x: 0, y: y - 90, width: size.width, height: 90)),
            with: .linearGradient(
                Gradient(colors: [.clear, TermInk.phosphor.color.opacity(0.20 * fade)]), startPoint: CGPoint(x: 0, y: y - 90),
                endPoint: CGPoint(x: 0, y: y)))
        context.fill(Path(CGRect(x: 0, y: y - 1, width: size.width, height: 2)), with: .color(TermInk.hot.color.opacity(0.85 * fade)))
    }

    private func tear(_ context: inout GraphicsContext, _ size: CGSize, _ k: Double) {
        let seed = (k * 16).rounded(.down)
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(TermInk.red.color.opacity(0.08)))
        var inverted = context
        inverted.blendMode = .difference
        for i in 0..<5 {
            let n = Double(i)
            let y = TermROM.hash(n, seed + 3) * size.height
            let h = 4 + 34 * TermROM.hash(n, seed + 5)
            let x = (TermROM.hash(n, seed + 7) - 0.5) * size.width
            inverted.fill(Path(CGRect(x: x, y: y, width: size.width, height: h)), with: .color(TermInk.phosphor.color.opacity(0.9)))
        }
    }

    /// In step with the page itself, whose edge it rides.
    private func seam(_ context: inout GraphicsContext, _ size: CGSize, _ k: Double) {
        let slide = min(1, k * 0.36 / (Double(Durations.fadeThrough) / 1000))
        let x = size.width * (1 - Curves.enter.value(at: slide))
        let fade = k < 0.7 ? 1 : (1 - k) / 0.3
        context.fill(
            Path(CGRect(x: x, y: 0, width: 70, height: size.height)),
            with: .linearGradient(
                Gradient(colors: [TermInk.phosphor.color.opacity(0.28 * fade), .clear]), startPoint: CGPoint(x: x, y: 0),
                endPoint: CGPoint(x: x + 70, y: 0)))
        context.fill(Path(CGRect(x: x - 1, y: 0, width: 2, height: size.height)), with: .color(TermInk.hot.color.opacity(0.9 * fade)))
        let frame = (k * 20).rounded(.down)
        for i in 0..<34 {
            let n = Double(i)
            let y = TermROM.hash(n, 21) * size.height
            let off = pow(TermROM.hash(n, 23), 2) * 90
            let glyph = TermROM.glyph(TermROM.hash(n * 7 + (calm ? 0 : frame), 25))
            let dot = 1.5 + TermROM.hash(n, 27)
            context.fill(
                glyph.applying(CGAffineTransform(a: dot, b: 0, c: 0, d: dot, tx: x + off, ty: y)),
                with: .color(TermInk.bright.color.opacity(fade * (1 - off / 110))))
        }
    }
}

// MARK: The character ROM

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

/// The theme chosen: the look being left whitens and collapses to a line and a dot, the tube is dark for a beat, then a
/// green dot grows into a line and the picture opens from it under an over-bright wash.
private struct TermPowerCycle: View {
    let progress: Double
    let leaving: Image?

    static let shut = 0.2
    static let lit = 0.42

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            if progress < Self.lit {
                let k = min(1, progress / Self.shut)
                let dot = max(0, min(1, (progress - Self.shut) / 0.12))
                ZStack {
                    Color.black
                    leaving.map { picture in
                        picture.frame(width: w, height: h, alignment: .topLeading).clipped()
                            .overlay(Color.white.opacity(0.85 * k))
                            .scaleEffect(y: max(0.003, 1 - k * k * k))
                            .opacity(k < 1 ? 1 : 0)
                    }
                    if k >= 1, dot < 1 {
                        Color.white.frame(width: max(4, w * (1 - dot)), height: 2).shadow(color: .white, radius: 6)
                    }
                }
            } else {
                opening(w, h, (progress - Self.lit) / (1 - Self.lit))
            }
        }
    }

    private func opening(_ w: CGFloat, _ h: CGFloat, _ progress: Double) -> some View {
            let line = min(1, progress / 0.25)
            let open = max(0, (progress - 0.25) / 0.45)
            let wash = max(0, 1 - (progress - 0.25) / 0.75)
            return ZStack {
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

/// An entry saved: a commit line at the foot of the window and bits thrown up from the Log button.
private struct TermCommitted: View {
    let progress: Double
    let from: CGRect?
    @Environment(\.look) private var look

    var body: some View {
        GeometryReader { geo in
            let fade = progress < 0.8 ? 1 : max(0, (1 - progress) / 0.2)
            let origin = from.map { CGPoint(x: $0.midX, y: $0.minY) } ?? CGPoint(x: geo.size.width - 60, y: geo.size.height - 60)
            ZStack(alignment: .bottomLeading) {
                Canvas { context, _ in
                    for k in 0..<14 {
                        let a = -Double.pi / 2 + (TermROM.hash(Double(k), 3) - 0.5) * 1.6
                        let v = 160 + 260 * TermROM.hash(Double(k), 5)
                        let s = progress * 1.4
                        let p = CGPoint(x: origin.x + cos(a) * v * s, y: origin.y + sin(a) * v * s + 90 * s * s)
                        let bit = TermROM.hash(Double(k), 9) < 0.5 ? "0" : "1"
                        let ink = progress < 0.13 ? TermInk.hot.color : TermInk.phosphor.color
                        context.draw(
                            Text(bit).font(look.font(TypeScale.monoM)).foregroundStyle(ink.opacity(pow(1 - progress, 1.2))), at: p)
                    }
                }
                Text("> saved [ ok ]")
                    .font(look.font(TypeScale.monoM))
                    .foregroundStyle(TermInk.bright.color)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(TermInk.tube.color.opacity(0.9))
                    .padding(.leading, Space.gutter)
                    // Over the bar that offers Undo, whose own steps it would cover.
                    .padding(.bottom, 250)
                    .opacity(fade)
            }
        }
    }
}
