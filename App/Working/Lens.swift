import Kit
import SwiftUI

/// Claude at work: the last four weeks as a field of hours, today at the top, a loupe gliding over it and drawing what
/// it passes into focus. The entries are this phone's own; nothing here is sent. Still, with the loupe at rest, under
/// Reduce Motion.
struct Lens: View {
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look
    @Environment(\.ambientTime) private var fixed
    @Environment(\.scenePhase) private var phase
    @State private var marks: [LensMark] = []
    @State private var began = Date()

    static let days = 28
    static let height: CGFloat = 248

    var body: some View {
        GeometryReader { box in
            let field = LensField(size: box.size)
            ZStack(alignment: .topLeading) {
                LensGround(field: field, marks: marks)
                TimelineView(.animation(minimumInterval: 1 / 30, paused: look.reduceMotion || fixed != nil || phase != .active)) { context in
                    let t = look.reduceMotion ? 0 : fixed ?? context.date.timeIntervalSince(began)
                    LensGlass(field: field, marks: marks, at: field.lens(at: t, over: marks))
                }
            }
        }
        .frame(height: Self.height)
        .accessibilityHidden(true)
        .onAppear {
            began = Date()
            marks = (0..<Self.days).flatMap { ago in
                journal.beads(on: journal.today.adding(days: -ago)).map { LensMark(ago: ago, minute: $0.minute, slot: $0.slot) }
            }
        }
    }
}

struct LensMark: Hashable {
    let ago: Int
    let minute: Int
    let slot: Int
}

/// Where hours and days fall: across, midnight to midnight; down, today to four weeks ago.
private struct LensField {
    let size: CGSize

    static let radius: CGFloat = 58
    static let zoom: CGFloat = 2.3
    private static let pad: CGFloat = 6

    var column: CGFloat { (size.width - 2 * Self.pad) / 24 }
    var row: CGFloat { (size.height - 2 * Self.pad) / CGFloat(Lens.days) }

    func cell(day: Int, hour: Double) -> CGPoint {
        CGPoint(x: Self.pad + (hour + 0.5) * column, y: Self.pad + (CGFloat(day) + 0.5) * row)
    }

    func point(_ mark: LensMark) -> CGPoint { cell(day: mark.ago, hour: Double(mark.minute) / 60 - 0.5) }

    /// From entry to entry, resting on each; with none, a slow figure that never repeats while anyone waits.
    func lens(at t: TimeInterval, over marks: [LensMark]) -> CGPoint {
        guard marks.isEmpty else {
            let hop = 1.5, i = (t / hop).rounded(.down)
            func rest(_ n: Double) -> CGPoint {
                let p = point(marks[min(marks.count - 1, Int(TermROM.hash(n, 3) * Double(marks.count)))])
                let inset = Self.radius * 0.6
                return CGPoint(x: min(max(p.x, inset), size.width - inset), y: min(max(p.y, inset), size.height - inset))
            }
            let k = min(1, (t / hop - i) / 0.72), ease = k * k * k * (k * (6 * k - 15) + 10)
            let a = rest(i), b = rest(i + 1)
            return CGPoint(x: a.x + (b.x - a.x) * ease, y: a.y + (b.y - a.y) * ease)
        }
        return CGPoint(
            x: size.width / 2 + (size.width / 2 - Self.radius * 0.8) * sin(t * 0.62 + 0.4),
            y: size.height / 2 + (size.height / 2 - Self.radius * 0.8) * sin(t * 0.91 + 0.3))
    }
}

/// The field held back: drawn once.
private struct LensGround: View {
    let field: LensField
    let marks: [LensMark]
    @Environment(\.look) private var look

    var body: some View {
        Canvas { context, _ in
            var dots = Path()
            for day in 0..<Lens.days {
                for hour in 0..<24 {
                    let p = field.cell(day: day, hour: Double(hour))
                    dots.addRect(CGRect(x: p.x - 0.6, y: p.y - 0.6, width: 1.2, height: 1.2))
                }
            }
            context.fill(dots, with: .color(look.palette.muted.color.opacity(0.5)))
            for mark in marks {
                let p = field.point(mark), r: CGFloat = 2
                let dot = CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)
                context.fill(look.theme.square ? Path(dot) : Path(ellipseIn: dot), with: .color(look.habitFill(slot: mark.slot).opacity(0.6)))
            }
        }
    }
}

/// The loupe at `at`: what lies under it at more than twice the size, on its own ground, in the theme's own rim.
private struct LensGlass: View {
    let field: LensField
    let marks: [LensMark]
    let at: CGPoint
    @Environment(\.look) private var look

    var body: some View {
        let r = LensField.radius
        ZStack {
            Canvas { context, _ in draw(&context, r) }
                .background(look.palette.bg.color)
                .clipShape(shape)
            LensRim(shape: shape)
        }
        .frame(width: 2 * r, height: 2 * r)
        .offset(x: at.x - r, y: at.y - r)
    }

    private var shape: AnyShape { look.theme.square ? AnyShape(Rectangle()) : AnyShape(Circle()) }

    private func draw(_ context: inout GraphicsContext, _ r: CGFloat) {
        let zoom = LensField.zoom
        func seen(_ p: CGPoint) -> CGPoint { CGPoint(x: r + (p.x - at.x) * zoom, y: r + (p.y - at.y) * zoom) }
        let reach = r / zoom
        let hours = max(0, Int((at.x - reach) / field.column) - 1)...min(23, Int((at.x + reach) / field.column) + 1)
        let days = max(0, Int((at.y - reach) / field.row) - 1)...min(Lens.days - 1, Int((at.y + reach) / field.row) + 1)
        guard hours.lowerBound <= hours.upperBound, days.lowerBound <= days.upperBound else { return }

        var grid = Path()
        for hour in hours {
            let x = seen(field.cell(day: 0, hour: Double(hour) - 0.5)).x
            grid.move(to: CGPoint(x: x, y: 0))
            grid.addLine(to: CGPoint(x: x, y: 2 * r))
        }
        context.stroke(grid, with: .color(look.palette.outline.color.opacity(0.28)), lineWidth: 0.7)

        if look.theme.square {
            for day in days {
                for hour in hours {
                    let p = seen(field.cell(day: day, hour: Double(hour)))
                    let glyph = TermROM.glyph(TermROM.hash(Double(day * 31 + hour), 5))
                    context.fill(
                        glyph.applying(CGAffineTransform(a: 1.3, b: 0, c: 0, d: 1.3, tx: p.x - 3.2, ty: p.y - 4.5)),
                        with: .color(look.palette.text.color.opacity(0.35)))
                }
            }
        } else {
            var dots = Path()
            for day in days {
                for hour in hours {
                    let p = seen(field.cell(day: day, hour: Double(hour)))
                    dots.addEllipse(in: CGRect(x: p.x - 1.6, y: p.y - 1.6, width: 3.2, height: 3.2))
                }
            }
            context.fill(dots, with: .color(look.palette.muted.color.opacity(0.55)))
        }
        for mark in marks where days.contains(mark.ago) {
            let p = seen(field.point(mark)), size: CGFloat = 6.5
            guard abs(p.x - r) < r + size, abs(p.y - r) < r + size else { continue }
            let bead = CGRect(x: p.x - size, y: p.y - size, width: 2 * size, height: 2 * size)
            let ink = look.habitFill(slot: mark.slot)
            context.fill(look.theme.square ? Path(bead) : Path(ellipseIn: bead), with: .color(ink))
            let ring = bead.insetBy(dx: -3, dy: -3)
            context.stroke(look.theme.square ? Path(ring) : Path(ellipseIn: ring), with: .color(ink.opacity(0.5)), lineWidth: 1)
        }
    }
}

/// The loupe's rim: the theme's round control where it has one, so Neon's is a lit tube and Terminal's a bracket; else
/// an ink ring.
private struct LensRim: View {
    let shape: AnyShape
    @Environment(\.look) private var look

    var body: some View {
        let skin = look.skin
        ZStack {
            if skin.drawsEdge(.roundButton) {
                skin.chrome(.roundButton, pressed: false, look: look)
            } else {
                shape.stroke(look.palette.text.color, lineWidth: 2)
                shape.stroke(look.palette.line.color, lineWidth: 1).padding(-5)
            }
        }
    }
}

/// The lens with what Claude is doing under it, in one word.
struct LensWorking: View {
    let word: String
    var stop: (() -> Void)?

    var body: some View {
        VStack(spacing: Space.s) {
            Lens()
            HStack {
                Text(word).type(TypeScale.bodyL, .muted).contentTransition(.opacity).changes(on: word)
                Spacer()
                if let stop { QuietButton("Stop", action: stop).accessibilityIdentifier("coach.stop") }
            }
            .frame(minHeight: Sizes.hitTarget)
        }
        .padding(.vertical, Space.xs)
    }
}
