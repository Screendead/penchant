import Engine
import Kit
import SwiftUI

/// An exercise's figure, looping at the movement's own tempo; under Reduce Motion, or with `animate` off, its most
/// telling pose held still. It only ticks while on screen and the app is active.
struct ExerciseFigure: View {
    /// A figure id; an unknown one draws "generic".
    let figure: String
    var animate = true
    @Environment(\.look) private var look
    @Environment(\.scenePhase) private var scenePhase
    @State private var onScreen = false

    var body: some View {
        let def = Fig.def(figure)
        Group {
            if animate && !look.reduceMotion {
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !onScreen || scenePhase != .active)) { tl in
                    let loop = tl.date.timeIntervalSinceReferenceDate / def.seconds
                    FigureFrame(figure: figure, def: def, t: loop - loop.rounded(.down))
                }
            } else {
                FigureFrame(figure: figure, def: def, t: def.still)
            }
        }
        .onAppear { onScreen = true }
        .onDisappear { onScreen = false }
        .accessibilityHidden(true)
    }
}

/// One frame of a figure, drawn in the theme's hand: Paper's ink, Neon's tubes, Terminal's phosphor cells.
struct FigureFrame: View {
    let figure: String
    let def: Fig.FigureDef
    let t: Double
    @Environment(\.look) private var look

    var body: some View {
        switch look.theme.id {
        case "neon": NeonFigure(figure: figure, def: def, t: t)
        case "terminal":
            Canvas { ctx, size in
                TerminalFigure.draw(FigureScene(figure: figure, def: def, t: t, size: size).marks, in: &ctx, size: size)
            }
        default:
            Canvas { ctx, size in
                PaperFigure.draw(
                    FigureScene(figure: figure, def: def, t: t, size: size).marks, in: &ctx, look: look)
            }
        }
    }
}

extension Fig {
    static func def(_ id: String) -> FigureDef { figureDefs[id] ?? figureDefs["generic"]! }

    /// A block's figure: its own id when this build draws it, else one read from its menu id and its name.
    static func id(for block: Block) -> String {
        if let f = block.figure, figureDefs[f] != nil { return f }
        let words = [block.variant?.replacingOccurrences(of: "-", with: " "), block.name].compactMap { $0 }
        for w in words { if let f = figure(forExercise: w) { return f } }
        return "generic"
    }

    /// A warm-up or stretch block's move, drawn by the matcher from its menu id ("worlds-greatest-stretch").
    static func id(forMove variant: String) -> String {
        figureDefs[variant] != nil ? variant : figure(forExercise: variant.replacingOccurrences(of: "-", with: " ")) ?? "generic"
    }

    nonisolated(unsafe) static var boundsCache: [String: Rect] = [:]

    /// The figure's reach over its whole loop, props included, so it never moves in its box.
    static func bounds(_ id: String, _ def: FigureDef) -> Rect {
        if let b = boundsCache[id] { return b }
        var l = Double.infinity, b = Double.infinity, r = -Double.infinity, top = -Double.infinity
        for i in 0..<24 {
            for p in def.rig(Double(i) / 24).points {
                l = min(l, p.dx)
                r = max(r, p.dx)
                b = min(b, p.dy)
                top = max(top, p.dy)
            }
        }
        if def.floor { b = min(b, 0) }
        let body = Rect.fromLTRB(l, b, r, top + Bones.headRadius)
        let out = def.extent.map { body.expandToInclude($0) } ?? body
        boundsCache[id] = out
        return out
    }
}

/// What one frame draws, in view points, in paint order; each theme only decides how a mark looks.
struct FigureScene {
    enum Ink { case body, hot, prop, trace, glow }

    enum Shape {
        case line(CGPoint, CGPoint)
        case circle(CGPoint, CGFloat, fill: Bool)
        case box(CGRect, CGFloat)
        case path([CGPoint], closed: Bool)
    }

    struct Mark {
        var shape: Shape
        var ink: Ink
        var alpha: Double
        var width: CGFloat
        /// The far side of a side view.
        var far = false
    }

    private(set) var marks: [Mark] = []
    /// The stroke every width is a multiple of.
    let stroke: CGFloat

    init(figure: String, def: Fig.FigureDef, t: Double, size: CGSize) {
        let world = Fig.bounds(figure, def)
        let side = min(size.width, size.height)
        // The same size of person in every figure, unless its width or its height would not fit.
        let scale = min(side / 2.2, size.width / (world.width + 0.35), size.height / (world.height + 0.35))
        let centre = world.center
        func map(_ p: Fig.Offset) -> CGPoint {
            CGPoint(x: size.width / 2 + (p.dx - centre.dx) * scale, y: size.height / 2 - (p.dy - centre.dy) * scale)
        }
        stroke = side * 0.034
        let rig = def.rig(t)

        if def.floor {
            let y = map(.zero).y + stroke * 0.5
            marks.append(Mark(shape: .line(CGPoint(x: stroke, y: y), CGPoint(x: size.width - stroke, y: y)), ink: .prop, alpha: 1, width: stroke * 0.4))
            if def.scroll > 0 {
                let step = 0.5 * scale
                let shift = (t * def.scroll * scale).truncatingRemainder(dividingBy: step)
                var x = -shift
                while x < size.width + step {
                    marks.append(
                        Mark(shape: .line(CGPoint(x: x, y: y + stroke * 0.8), CGPoint(x: x + step * 0.3, y: y + stroke * 0.8)),
                             ink: .prop, alpha: 0.5, width: stroke * 0.4))
                    x += step
                }
            }
        }
        let props = PropMarks(map: map, scale: scale, stroke: stroke * 0.55)
        def.back?(props, rig, t)
        marks += props.take()

        if let trace = def.trace {
            for joint in def.frontView ? [trace, trace + "2"] : [trace] {
                let points = (0...48).map { map(def.rig(Double($0) / 48)[joint]) }
                marks.append(Mark(shape: .path(points, closed: false), ink: .trace, alpha: 0.35, width: stroke * 0.3))
            }
        }

        typealias Seg = (name: String, a: String, b: String, far: Bool)
        var segs: [Seg] = []
        func seg(_ name: String, _ a: String, _ b: String, far: Bool = false) {
            segs.append((name, a, b, far && !def.frontView))
        }
        func root(_ joint: String, _ fallback: String) -> String { rig.j[joint] != nil ? joint : fallback }
        func leg(_ s: String, far: Bool = false) {
            seg("thigh\(s)", root("legRoot\(s)", "hip"), "knee\(s)", far: far)
            seg("shin\(s)", "knee\(s)", "ankle\(s)", far: far)
            seg("foot\(s)", "heel\(s)", "toe\(s)", far: far)
        }
        func arm(_ s: String, far: Bool = false) {
            seg("upper\(s)", root("armRoot\(s)", "shoulder"), "elbow\(s)", far: far)
            seg("fore\(s)", "elbow\(s)", "wrist\(s)", far: far)
        }
        func draw(_ list: [Seg]) {
            // A limb hidden behind the body has no joints in the rig.
            for (name, a, b, far) in list where rig.j[a] != nil && rig.j[b] != nil {
                let hot = def.highlight.contains(name)
                let alpha: Double =
                    switch (hot, far) {
                    case (true, false): 1
                    case (false, false): 0.62
                    case (true, true): 0.42
                    case (false, true): 0.26
                    }
                marks.append(
                    Mark(shape: .line(map(rig[a]), map(rig[b])), ink: hot ? .hot : .body, alpha: alpha, width: stroke, far: far))
            }
        }

        arm("2", far: true)
        leg("2", far: true)
        leg("")
        seg("torso", "hip", "shoulder")
        if def.frontView {
            seg("torso", "legRoot2", "legRoot")
            seg("torso", "armRoot2", "armRoot")
        }
        seg("neck", "shoulder", "neck")
        let behind = segs
        segs = []
        arm("")

        let glow = def.pulse?(t) ?? 0
        if glow > 0 {
            for (name, a, b, far) in behind + segs where def.highlight.contains(name) {
                marks.append(
                    Mark(shape: .line(map(rig[a]), map(rig[b])), ink: .glow, alpha: (0.1 + 0.3 * glow) * (far ? 0.5 : 1),
                         width: stroke * (1.9 + 1.1 * glow), far: far))
            }
        }
        draw(behind)
        marks.append(Mark(shape: .circle(map(rig["head"]), (Fig.Bones.headRadius + 0.02) * scale, fill: true), ink: .body, alpha: 0.62, width: stroke))
        draw(segs)
        def.front?(props, rig, t)
        marks += props.take()
    }
}

/// The figure's props as marks; a class because the figure code draws through a protocol it does not own.
private final class PropMarks: Fig.PropCanvas {
    let map: (Fig.Offset) -> CGPoint
    let scale: CGFloat
    let stroke: CGFloat
    private var out: [FigureScene.Mark] = []

    init(map: @escaping (Fig.Offset) -> CGPoint, scale: CGFloat, stroke: CGFloat) {
        self.map = map
        self.scale = scale
        self.stroke = stroke
    }

    func take() -> [FigureScene.Mark] {
        defer { out = [] }
        return out
    }

    func drawLine(_ a: Fig.Offset, _ b: Fig.Offset, weight: Double, faint: Bool) {
        out.append(.init(shape: .line(map(a), map(b)), ink: .prop, alpha: faint ? 0.45 : 1, width: stroke * weight))
    }

    func drawCircle(_ c: Fig.Offset, _ r: Double, fill: Bool) {
        out.append(.init(shape: .circle(map(c), r * scale, fill: fill), ink: .prop, alpha: 1, width: stroke))
    }

    func drawBox(_ r: Fig.Rect, radius: Double) {
        let a = map(r.topLeft)
        let b = map(r.bottomRight)
        let rect = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
        out.append(.init(shape: .box(rect, radius * scale), ink: .prop, alpha: 1, width: stroke))
    }

    func drawPath(_ points: [Fig.Offset], faint: Bool, close: Bool, hot: Bool) {
        out.append(
            .init(shape: .path(points.map(map), closed: close), ink: hot ? .hot : .prop, alpha: faint ? 0.45 : 1, width: stroke))
    }
}

extension FigureScene.Shape {
    var path: Path {
        var p = Path()
        switch self {
        case .line(let a, let b):
            p.move(to: a)
            p.addLine(to: b)
        case .circle(let c, let r, _):
            p.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
        case .box(let rect, let radius):
            p.addRoundedRect(in: rect, cornerSize: CGSize(width: radius, height: radius))
        case .path(let points, let closed):
            p.addLines(points)
            if closed { p.closeSubpath() }
        }
        return p
    }
}

/// Paper: ink lines, the working segments in the Train palette's dusk. Each run of marks sharing an ink and a
/// strength is drawn opaque into one faded layer, so joints where strokes overlap never darken.
private enum PaperFigure {
    static func draw(_ marks: [FigureScene.Mark], in ctx: inout GraphicsContext, look: Look) {
        let train = look.theme.trainPalette(look.brightness)
        let body = look.palette.text
        let hot = train.dusk.ink
        let prop = look.palette.outline
        func color(_ ink: FigureScene.Ink) -> RGBA {
            switch ink {
            case .body: body
            case .hot, .trace, .glow: hot
            case .prop: prop
            }
        }
        var i = 0
        while i < marks.count {
            var j = i + 1
            while j < marks.count, marks[j].ink == marks[i].ink, marks[j].alpha == marks[i].alpha { j += 1 }
            let run = marks[i..<j]
            let token = color(marks[i].ink)
            let ink = token.solid
            // The layer is faded, not each stroke in it.
            var faded = ctx
            faded.opacity = marks[i].alpha * token.alpha
            faded.drawLayer { layer in
                for m in run {
                    let path = m.shape.path
                    let style = StrokeStyle(lineWidth: m.width, lineCap: .round, lineJoin: .round)
                    switch m.shape {
                    case .circle(_, _, let fill) where fill:
                        layer.fill(path, with: .color(ink))
                    case .box:
                        layer.fill(path, with: .color(ink.opacity(0.18)))
                        layer.stroke(path, with: .color(ink), style: style)
                    default:
                        layer.stroke(path, with: .color(ink), style: style)
                    }
                }
            }
            i = j
        }
    }
}

extension RGBA {
    fileprivate var solid: Color { RGBA(UInt32(r) << 24 | UInt32(g) << 16 | UInt32(b) << 8 | 0xFF).color }
}

/// Neon: the body a cyan tube, the working segments pink, the head an outlined ring, props in violet glass.
private struct NeonFigure: View {
    let figure: String
    let def: Fig.FigureDef
    let t: Double

    var body: some View {
        GeometryReader { geo in
            let scene = FigureScene(figure: figure, def: def, t: t, size: geo.size)
            let w = max(1.5, scene.stroke * 0.42)
            ZStack {
                NeonTube(PathShape(path: group(scene, .prop)), ink: .cyan, width: max(1, w * 0.6), power: 0.45, spread: 0.6, glow: .blurred, glass: false)
                NeonTube(PathShape(path: group(scene, .trace)), ink: .pink, width: max(1, w * 0.5), power: 0.35, spread: 0.5, glow: .blurred, glass: false)
                NeonTube(PathShape(path: group(scene, .body, far: true) + group(scene, .hot, far: true)), ink: .cyan, width: w, power: 0.4, spread: 0.6, glow: .blurred, glass: false)
                NeonTube(PathShape(path: group(scene, .body, far: false)), ink: .cyan, width: w, glow: .blurred, glass: false)
                NeonTube(PathShape(path: group(scene, .hot, far: false)), ink: .pink, width: w, glow: .blurred, glass: false)
            }
        }
    }

    private func group(_ scene: FigureScene, _ ink: FigureScene.Ink, far: Bool? = nil) -> Path {
        var p = Path()
        for m in scene.marks where m.ink == ink && (far == nil || m.far == far) {
            if case .circle(let c, let r, _) = m.shape, ink == .body {
                // A lit sign has no filled discs: the head is a ring of tube.
                p.addEllipse(in: CGRect(x: c.x - r * 0.8, y: c.y - r * 0.8, width: 1.6 * r, height: 1.6 * r))
            } else {
                p.addPath(m.shape.path)
            }
        }
        return p
    }
}

private struct PathShape: Shape {
    let path: Path
    /// The tube draws into a larger canvas, so the frame's own origin moves with `rect`.
    func path(in rect: CGRect) -> Path { path.offsetBy(dx: rect.minX, dy: rect.minY) }
}

private func + (a: Path, b: Path) -> Path {
    var p = a
    p.addPath(b)
    return p
}

/// Terminal: every mark rasterised onto a coarse grid of phosphor cells, the working segments bright, with a glow.
private enum TerminalFigure {
    static func draw(_ marks: [FigureScene.Mark], in ctx: inout GraphicsContext, size: CGSize) {
        let cell = max(2, (min(size.width, size.height) / 64).rounded())
        var layers: [(Color, Set<Cell>)] = []
        func ink(_ m: FigureScene.Mark) -> Color {
            switch m.ink {
            case .hot: m.far ? TermInk.dim.color : TermInk.bright.color
            case .glow: TermInk.phosphor.color.opacity(0.5 * m.alpha)
            case .trace: TermInk.faint.color
            case .prop: m.alpha < 1 ? TermInk.faint.color : TermInk.dim.color
            case .body: m.far ? TermInk.faint.color : TermInk.phosphor.color.opacity(0.75)
            }
        }
        for m in marks {
            var cells = Set<Cell>()
            let thick = max(1, Int((m.width / cell).rounded()))
            switch m.shape {
            case .line(let a, let b): cells.formUnion(Cell.line(a, b, cell: cell, thick: thick))
            case .path(let points, let closed):
                for (a, b) in zip(points, points.dropFirst() + (closed ? [points[0]] : [])) {
                    cells.formUnion(Cell.line(a, b, cell: cell, thick: max(1, thick - 1)))
                }
            case .circle(let c, let r, let fill): cells.formUnion(Cell.disc(c, r, cell: cell, ring: !fill || m.ink == .body))
            case .box(let rect, _):
                let corners = [rect.origin, CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY)]
                for (a, b) in zip(corners, corners.dropFirst() + [corners[0]]) { cells.formUnion(Cell.line(a, b, cell: cell, thick: 1)) }
            }
            layers.append((ink(m), cells))
        }
        let hot = layers.enumerated().filter { marks[$0.offset].ink == .hot && !marks[$0.offset].far }.flatMap(\.element.1)
        ctx.drawLayer { glow in
            glow.addFilter(.blur(radius: cell * 1.5))
            for c in hot { glow.fill(Path(c.rect(cell)), with: .color(TermInk.phosphor.color.opacity(0.6))) }
        }
        for (color, cells) in layers {
            var p = Path()
            for c in cells { p.addRect(c.rect(cell)) }
            ctx.fill(p, with: .color(color))
        }
    }

    struct Cell: Hashable {
        let x: Int
        let y: Int

        func rect(_ size: CGFloat) -> CGRect {
            CGRect(x: CGFloat(x) * size, y: CGFloat(y) * size, width: size - 0.5, height: size - 0.5)
        }

        static func line(_ a: CGPoint, _ b: CGPoint, cell: CGFloat, thick: Int) -> Set<Cell> {
            var out = Set<Cell>()
            let steps = max(1, Int((max(abs(b.x - a.x), abs(b.y - a.y)) / cell).rounded(.up)) * 2)
            let lo = -(thick - 1) / 2
            for i in 0...steps {
                let f = CGFloat(i) / CGFloat(steps)
                let x = Int(((a.x + (b.x - a.x) * f) / cell).rounded(.down))
                let y = Int(((a.y + (b.y - a.y) * f) / cell).rounded(.down))
                for dx in lo..<(lo + thick) { for dy in lo..<(lo + thick) { out.insert(Cell(x: x + dx, y: y + dy)) } }
            }
            return out
        }

        static func disc(_ c: CGPoint, _ r: CGFloat, cell: CGFloat, ring: Bool) -> Set<Cell> {
            var out = Set<Cell>()
            let n = Int((r / cell).rounded(.up)) + 1
            let cx = Int((c.x / cell).rounded(.down))
            let cy = Int((c.y / cell).rounded(.down))
            for dx in -n...n {
                for dy in -n...n {
                    let d = (CGFloat(dx * dx + dy * dy)).squareRoot() * cell
                    if ring ? abs(d - r) < cell * 0.75 : d <= r { out.insert(Cell(x: cx + dx, y: cy + dy)) }
                }
            }
            return out
        }
    }
}
