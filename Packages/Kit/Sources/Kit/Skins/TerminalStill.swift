import SwiftUI

/// Terminal without motion or shaders: what widgets, the Lock Screen and the Watch draw, and the app's fallback
/// until its full skin registers. The app's `TerminalSkin` draws the same chrome and scope, and adds the rain, the
/// glass, the moving beam and the moments.
public struct TerminalStill: Skin, TranscriptMarks {
    public init() {}

    public func chrome(_ part: SkinPart, pressed: Bool, look: Look) -> AnyView? { TerminalArt.chrome(part, pressed: pressed) }

    public func chromeMotion(_ part: SkinPart, look: Look, t: TimeInterval) -> AnyView? {
        part == .primaryButton ? AnyView(TermCursor()) : nil
    }

    public func drawsEdge(_ part: SkinPart) -> Bool { TerminalArt.drawsEdge(part) }

    public func card(_ card: SkinCard, look: Look) -> AnyView? { TerminalArt.card(card, look: look) }

    public var drawsCardEdge: Bool { true }

    public func dialRest(look: Look, diameter: CGFloat) -> AnyView? { AnyView(TerminalRange(diameter: diameter)) }

    public func dialFace(look: Look, t: TimeInterval, diameter: CGFloat, beads: [SkinBead]) -> AnyView? {
        AnyView(TerminalScope(diameter: diameter, beam: TerminalArt.restingBeam, hits: []))
    }

    public func transcript(_ role: TranscriptRole) -> TranscriptStyle { TerminalArt.transcript(role) }

    public func spinner(look: Look) -> (frames: [String], ms: Int) { TerminalArt.spinner(look: look) }

    public func statusTag(_ status: TranscriptStatus, look: Look) -> (text: String, color: Color)? {
        TerminalArt.statusTag(status)
    }

    public func headingGlow(_ style: TypeStyle, look: Look) -> [SkinShadow] { TerminalArt.glow(style, look: look) }

    public func chartLook(look: Look) -> ChartLook { TerminalArt.chartLook(look) }
}

/// The pieces of Terminal both skins draw.
public enum TerminalArt {
    /// Two o'clock, in radians from +x clockwise: where the beam rests when nothing moves.
    public static let restingBeam = -Double.pi / 6

    public static func transcript(_ role: TranscriptRole) -> TranscriptStyle {
        switch role {
        case .person: TranscriptStyle(shape: .line, type: TypeScale.monoM, prefix: "> ")
        case .coach: TranscriptStyle(shape: .line, type: TypeScale.monoM, typedMs: 6)
        case .working: TranscriptStyle(shape: .line, type: TypeScale.monoM, ink: .muted)
        case .action: TranscriptStyle(shape: .outline, type: TypeScale.monoM)
        }
    }

    /// The working line's spinner: `|/-\` every 100 ms, every 250 ms under Dim Flashing Lights.
    public static func spinner(look: Look) -> (frames: [String], ms: Int) {
        (["|", "/", "-", "\\"], look.dimFlashingLights ? 250 : 100)
    }

    public static func statusTag(_ status: TranscriptStatus) -> (text: String, color: Color) {
        switch status {
        case .ok: ("[ ok ]", TermAnsi.green.color)
        case .warn: ("[warn]", TermAnsi.yellow.color)
        case .fail: ("[fail]", TermAnsi.red.color)
        }
    }

    /// Glow text: red and blue copies 0.6 pt either side and the ink blurred over 0.45 of the size.
    public static func glow(_ style: TypeStyle, look: Look) -> [SkinShadow] {
        [
            SkinShadow(TermInk.red.color.opacity(0.22), radius: 0, x: -0.6),
            SkinShadow(TermInk.blue.color.opacity(0.22), radius: 0, x: 0.6),
            SkinShadow(look.palette.text.color.opacity(0.55), radius: 0.45 * style.size / 2),
        ]
    }

    public static func chartLook(_ look: Look) -> ChartLook {
        var chart = ChartLook.terminal(look)
        chart.glow = [SkinShadow(look.palette.accent.color.opacity(0.35), radius: 3)]
        return chart
    }

    /// Whether the primary button's block cursor shows at `t`: the first half of each second.
    public static func cursorOn(_ t: TimeInterval) -> Bool {
        t.truncatingRemainder(dividingBy: 1) < 0.5
    }

    public static func drawsEdge(_ part: SkinPart) -> Bool {
        switch part {
        case .roundButton, .chip, .choiceRow, .field, .undoBar: true
        default: false
        }
    }

    @MainActor public static func card(_ card: SkinCard, look: Look) -> AnyView? {
        AnyView(TermPane(pressed: false, bright: card == .needCard, caption: card == .tile ? nil : look.font(TypeScale.monoS)))
    }

    @MainActor public static func chrome(_ part: SkinPart, pressed: Bool) -> AnyView? {
        switch part {
        case .primaryButton:
            AnyView(TermBrackets(stroke: 2, out: 3, serif: nil, glow: true, pressed: pressed))
        case .roundButton, .chip:
            AnyView(TermBrackets(stroke: 1.5, out: 2, serif: 5, glow: false, pressed: pressed))
        case .quietButton, .linkRow:
            pressed ? AnyView(TermInvert()) : nil
        case .logButton:
            AnyView(TermLogBlock(pressed: pressed))
        case .choiceRow, .field, .undoBar:
            AnyView(TermPane(pressed: pressed))
        case .bar:
            AnyView(TermStatusRule())
        }
    }
}

/// Inverts what is under it: Terminal's press.
struct TermInvert: View {
    var body: some View {
        Rectangle().fill(TermInk.phosphor.color).blendMode(.difference)
    }
}

/// The block cursor at the end of a filled command.
public struct TermCursor: View {
    public init() {}

    public var body: some View {
        Canvas { context, size in
            // A short button is all label: a cursor there sits on its last letter.
            guard size.width > 160 else { return }
            let h = min(16, 0.4 * size.height)
            let block = CGRect(x: size.width - 10 - 0.6 * h, y: (size.height - h) / 2, width: 0.6 * h, height: h)
            context.fill(Path(block), with: .color(TermInk.tube.color))
        }
    }
}

/// A command's brackets, standing `out` points outside the box, with serifs and an optional glow copy.
struct TermBrackets: View {
    let stroke: CGFloat
    let out: CGFloat
    let serif: CGFloat?
    let glow: Bool
    let pressed: Bool

    var body: some View {
        Canvas { context, size in
            let box = CGRect(origin: .zero, size: size).insetBy(dx: Self.room - out, dy: Self.room - out)
            let path = Self.brackets(box, serif: serif ?? min(10, box.width / 6))
            if glow {
                context.stroke(path, with: .color(TermInk.phosphor.color.opacity(0.16)), lineWidth: stroke + 3)
            }
            context.stroke(path, with: .color(TermInk.phosphor.color), style: StrokeStyle(lineWidth: stroke, lineCap: .square))
        }
        .padding(-Self.room)
        .overlay { if pressed { TermInvert() } }
    }

    /// Drawn outside the box, where a canvas its size would clip them.
    static let room: CGFloat = 8

    static func brackets(_ r: CGRect, serif s: CGFloat) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX + s, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + s, y: r.maxY))
        p.move(to: CGPoint(x: r.maxX - s, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - s, y: r.maxY))
        return p
    }
}

/// A pane: a faint phosphor frame with full-strength corner legs, and on a card its address in the top edge; a hot
/// frame while held.
struct TermPane: View {
    let pressed: Bool
    var bright = false
    var caption: Font?

    var body: some View {
        Canvas { context, size in
            let r = CGRect(origin: .zero, size: size).insetBy(dx: Self.room + 0.5, dy: Self.room + 0.5)
            context.stroke(Path(r.insetBy(dx: -1.5, dy: -1.5)), with: .color(TermInk.phosphor.color.opacity(0.05)), lineWidth: 3)
            var frame = context
            if let caption {
                let address = String(format: "0x%02X", Int(r.width * 7 + r.height * 3) & 0xFF)
                let words = context.resolve(Text(address).font(caption).foregroundStyle(TermInk.dim.color))
                let box = words.measure(in: size)
                if box.width < r.width / 3 {
                    let at = CGPoint(x: r.maxX - 18 - box.width / 2, y: r.minY)
                    frame.clip(to: Path(CGRect(x: at.x - box.width / 2 - 4, y: r.minY - 2, width: box.width + 8, height: 4)), options: .inverse)
                    context.draw(words, at: at)
                }
            }
            frame.stroke(Path(r), with: .color(TermInk.phosphor.color.opacity(pressed || bright ? 0.72 : 0.42)), lineWidth: 1)
            let leg = min(bright ? 14 : 7, r.width / 3, r.height / 3)
            var corners = Path()
            let ends: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
                (r.minX, r.minY, 1, 1), (r.maxX, r.minY, -1, 1), (r.minX, r.maxY, 1, -1), (r.maxX, r.maxY, -1, -1),
            ]
            for (x, y, dx, dy) in ends {
                corners.move(to: CGPoint(x: x + dx * leg, y: y))
                corners.addLine(to: CGPoint(x: x, y: y))
                corners.addLine(to: CGPoint(x: x, y: y + dy * leg))
            }
            context.stroke(corners, with: .color(pressed ? TermInk.hot.color : TermInk.phosphor.color), lineWidth: 2)
        }
        .padding(-Self.room)
    }

    static let room: CGFloat = 8
}

/// A glyph as rows of square cells, `#` lit, as many rows as columns.
public struct TermBitmap: Sendable, Hashable {
    public let rows: [String]

    public init(_ rows: [String]) { self.rows = rows }

    public var side: Int { rows.count }

    /// The Log button's plus; the app's icon set draws the same one.
    public static let plus = TermBitmap([
        ".....#.....",
        ".....#.....",
        ".....#.....",
        ".....#.....",
        ".....#.....",
        "###########",
        ".....#.....",
        ".....#.....",
        ".....#.....",
        ".....#.....",
        ".....#.....",
    ])

    /// The cell, in points, that makes `cells` of them span about `span` points and is a whole number of device
    /// pixels, so every edge is crisp.
    public static func cell(_ cells: Int, spanning span: CGFloat, scale: CGFloat) -> CGFloat {
        max(1, (span * scale / CGFloat(cells)).rounded()) / scale
    }

    /// A square of `cells` cells centred in `size`, its origin on a device pixel.
    public static func block(_ cells: Int, cell: CGFloat, centredIn size: CGSize, scale: CGFloat) -> CGRect {
        let side = CGFloat(cells) * cell
        func snap(_ v: CGFloat) -> CGFloat { (v * scale).rounded() / scale }
        return CGRect(x: snap((size.width - side) / 2), y: snap((size.height - side) / 2), width: side, height: side)
    }

    /// The lit cells, centred in `size`.
    public func path(cell: CGFloat, centredIn size: CGSize, scale: CGFloat) -> Path {
        let frame = Self.block(side, cell: cell, centredIn: size, scale: scale)
        var path = Path()
        for (y, row) in rows.enumerated() {
            var run: (start: Int, length: Int)?
            for (x, mark) in (row + ".").enumerated() {
                if mark == "#" {
                    run = (run?.start ?? x, (run?.length ?? 0) + 1)
                } else if let lit = run {
                    path.addRect(
                        CGRect(
                            x: frame.minX + CGFloat(lit.start) * cell, y: frame.minY + CGFloat(y) * cell,
                            width: CGFloat(lit.length) * cell, height: cell))
                    run = nil
                }
            }
        }
        return path
    }
}

/// The Log button as a phosphor block: scanlines, a plus cut out, bright brackets on the button's own bounds. It
/// covers the round button beneath it and draws nothing outside it, so the row's gaps are the layout's.
struct TermLogBlock: View {
    let pressed: Bool

    static let bracketGap: CGFloat = 4

    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            let bounds = CGRect(x: (size.width - side) / 2, y: (size.height - side) / 2, width: side, height: side)
            let r = bounds.insetBy(dx: Self.bracketGap, dy: Self.bracketGap)
            context.fill(Path(bounds), with: .color(TermInk.tube.color))
            context.fill(Path(r), with: .color(pressed ? TermInk.hot.color : TermInk.phosphor.color))
            var y = r.minY + 1
            while y < r.maxY {
                context.fill(Path(CGRect(x: r.minX, y: y, width: r.width, height: 1)), with: .color(TermInk.tube.color.opacity(0.18)))
                y += 3
            }
            let scale = context.environment.displayScale
            let plus = TermBitmap.plus
            let cell = TermBitmap.cell(plus.side, spanning: r.width / 2, scale: scale)
            context.fill(plus.path(cell: cell, centredIn: size, scale: scale), with: .color(TermInk.tube.color))
            let brackets = TermBrackets.brackets(bounds.insetBy(dx: 1, dy: 1), serif: 0.2 * side)
            context.stroke(brackets, with: .color(TermInk.bright.color), style: StrokeStyle(lineWidth: 2, lineCap: .square))
        }
    }
}

/// The bar as a status line: a rule along the top over a faint band.
struct TermStatusRule: View {
    var body: some View {
        VStack(spacing: 0) {
            TermInk.phosphor.color.opacity(0.55).frame(height: 1)
            TermInk.phosphor.color.opacity(0.07).frame(height: 3)
            Spacer(minLength: 0)
        }
    }
}

/// The radar scope at rest: dotted range rings and crosshair.
public struct TerminalRange: View {
    let diameter: CGFloat

    public init(diameter: CGFloat) { self.diameter = diameter }

    public var body: some View {
        Canvas { context, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let r = DialGeometry.rim * size.width / DialGeometry.diameter
            var dots = Path()
            for ring in [0.36, 0.68] {
                let rr = r * ring
                let count = max(12, Int(2 * .pi * rr / 5))
                for k in 0..<count {
                    let a = Double(k) / Double(count) * 2 * .pi
                    dots.addRect(CGRect(x: c.x + rr * cos(a) - 0.6, y: c.y + rr * sin(a) - 0.6, width: 1.2, height: 1.2))
                }
            }
            var d: CGFloat = -r
            while d <= r {
                dots.addRect(CGRect(x: c.x + d - 0.6, y: c.y - 0.6, width: 1.2, height: 1.2))
                dots.addRect(CGRect(x: c.x - 0.6, y: c.y + d - 0.6, width: 1.2, height: 1.2))
                d += 5
            }
            context.fill(dots, with: .color(TermInk.phosphor.color.opacity(0.22)))
        }
        .frame(width: diameter, height: diameter)
    }
}

/// What moves on the scope: the sweep trailing the beam, and a square ring opening round each bead the beam has just
/// crossed.
public struct TerminalScope: View {
    /// A bead the beam crossed `age` seconds ago; `center` is from the dial's middle, in points.
    public struct Hit: Sendable, Hashable {
        public let center: CGPoint
        public let slot: Int
        public let age: Double

        public init(center: CGPoint, slot: Int, age: Double) {
            self.center = center
            self.slot = slot
            self.age = age
        }
    }

    public static let hitSeconds = 1.4

    let diameter: CGFloat
    let beam: Double
    let hits: [Hit]
    @Environment(\.look) private var look

    /// `beam` is in radians from +x, clockwise on screen.
    public init(diameter: CGFloat, beam: Double, hits: [Hit]) {
        self.diameter = diameter
        self.beam = beam
        self.hits = hits
    }

    public var body: some View {
        let phosphor = TermInk.phosphor.color
        let hot = TermInk.hot.color
        let palette = look.palette
        let beam = beam
        let hits = hits
        Canvas { context, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let unit = size.width / DialGeometry.diameter
            let r = DialGeometry.rim * unit
            let trail = 0.42 * Double.pi
            var wedge = Path()
            wedge.move(to: c)
            wedge.addArc(center: c, radius: r, startAngle: .radians(beam - trail), endAngle: .radians(beam), clockwise: false)
            wedge.closeSubpath()
            let span = trail / (2 * .pi)
            let sweep = Gradient(stops: [
                .init(color: phosphor.opacity(0), location: 0),
                .init(color: phosphor.opacity(0.05), location: 0.6 * span),
                .init(color: phosphor.opacity(0.3), location: span),
            ])
            context.fill(wedge, with: .conicGradient(sweep, center: c, angle: .radians(beam - trail)))
            var line = Path()
            line.move(to: c)
            line.addLine(to: CGPoint(x: c.x + r * cos(beam), y: c.y + r * sin(beam)))
            context.stroke(line, with: .color(phosphor.opacity(0.18)), lineWidth: 5)
            context.stroke(line, with: .color(hot.opacity(0.9)), lineWidth: 1.4)

            for hit in hits where hit.age >= 0 && hit.age < Self.hitSeconds {
                let u = hit.age / Self.hitSeconds
                let side = (18 + 16 * u) * max(unit, 0.6)
                let p = CGPoint(x: c.x + hit.center.x, y: c.y + hit.center.y)
                let hue = palette.habit(hit.slot, from: palette.data).color
                context.stroke(
                    Path(CGRect(x: p.x - side / 2, y: p.y - side / 2, width: side, height: side)),
                    with: .color(hue.opacity(0.8 * (1 - u))), lineWidth: 1.2)
            }
        }
        .frame(width: diameter, height: diameter)
    }
}
