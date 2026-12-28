import Kit
import SwiftUI

/// What a chart draws, in the axis' own terms: a bucket's index across, an amount up. `ChartMarks` decides it all; the
/// canvas only paints, so a chart costs one view however many buckets it has.
struct ChartDrawing: Equatable {
    struct Bar: Equatable {
        let x: Int
        let y: Double
        var pale = false
    }

    struct Line: Equatable {
        /// Left to right; a bucket without a value is left out and the line runs over it.
        let points: [Bar]
        let ink: Color
        var width: CGFloat = 2
        var dash: [CGFloat] = []
        /// A point on every value, as mood and weight have.
        var dots: CGFloat = 0
        /// Rings, not filled points: an urge is no entry.
        var hollow = false
        /// The wash from the line to the foot, for a curve that stands in for bars.
        var filled = false
    }

    struct Tick<Value: Equatable>: Equatable {
        let at: Value
        let words: String
    }

    var bars: [Bar] = []
    var barInk = Color.clear
    var lines: [Line] = []
    var buckets: Int
    var top: Double
    var foot: Double = 0
    var xTicks: [Tick<Int>] = []
    var yTicks: [Tick<Double>] = []
    /// A goal's range; its ends are drawn dashed where they are inside the chart.
    var band: ClosedRange<Double>?
    var rule: Double?
    var picked: Int?

    /// Two to five round steps over `foot...top`, and nothing past the top.
    static func ticks(_ foot: Double, _ top: Double, words: (Double) -> String) -> [Tick<Double>] {
        let rough = (top - foot) / 3
        guard rough > 0, rough.isFinite else { return [] }
        let power = pow(10, floor(log10(rough)))
        let step = [1, 2, 5, 10].map { $0 * power }.first { $0 >= rough * 0.65 } ?? 10 * power
        return stride(from: (foot / step).rounded(.up) * step, through: top, by: step).map { Tick(at: $0, words: words($0)) }
    }
}

struct ChartCanvas: View {
    let drawing: ChartDrawing
    let height: CGFloat
    /// The bucket under a touch, dragged and then tapped; nil leaves the chart still.
    var dragged: ((Int) -> Void)?
    var tapped: ((Int) -> Void)?
    @Environment(\.look) private var look
    /// The width the amounts take at the right, as last drawn, so a touch finds the bucket the eye does.
    @State private var frame = CGRect.zero

    var body: some View {
        ChartPaint(drawing: drawing, look: look)
            .equatable()
            .frame(height: height)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { frame = CGRect(origin: .zero, size: $0) }
            .contentShape(Rectangle())
            .modifier(ChartTouch(dragged: dragged.map { d in { d(bucket($0)) } }, tapped: tapped.map { t in { t(bucket($0)) } }))
    }

    private func bucket(_ at: CGPoint) -> Int {
        let width = max(frame.width - ChartPaint.gutter(drawing, look), 1)
        return min(drawing.buckets - 1, max(0, Int(at.x / width * CGFloat(drawing.buckets))))
    }
}

private struct ChartTouch: ViewModifier {
    let dragged: ((CGPoint) -> Void)?
    let tapped: ((CGPoint) -> Void)?

    func body(content: Content) -> some View {
        if let dragged, let tapped {
            content
                .simultaneousGesture(DragGesture(minimumDistance: 10).onChanged { dragged($0.location) })
                .onTapGesture { tapped($0) }
        } else {
            content
        }
    }
}

private struct ChartPaint: View, Equatable {
    let drawing: ChartDrawing
    let look: Look
    @Environment(\.dynamicTypeSize) private var size

    nonisolated static func == (a: ChartPaint, b: ChartPaint) -> Bool {
        a.drawing == b.drawing && a.look.theme.id == b.look.theme.id && a.look.brightness == b.look.brightness
    }

    /// Room for the amounts, by their characters: measured text would need the canvas' own context.
    static func gutter(_ drawing: ChartDrawing, _ look: Look) -> CGFloat {
        let style = look.chartLook.axis
        let scale = UIFontMetrics(forTextStyle: .footnote).scaledValue(for: style.size) / style.size
        let longest = drawing.yTicks.map(\.words.count).max() ?? 0
        return CGFloat(longest) * style.size * 0.62 * min(scale, 2.2) + Space.xs
    }

    var body: some View {
        let chart = look.chartLook
        let font = look.font(chart.axis)
        Canvas { context, box in
            func words(_ text: String) -> GraphicsContext.ResolvedText {
                context.resolve(Text(text).font(font).foregroundStyle(chart.axisInk))
            }
            let line = words("0").measure(in: box).height
            let gutter = max(drawing.yTicks.map { words($0.words).measure(in: box).width }.max() ?? 0, 0) + Space.xs
            let plot = CGRect(x: 0, y: line / 2, width: box.width - gutter, height: box.height - line * 1.5 - Space.xxs)
            let pitch = plot.width / CGFloat(max(drawing.buckets, 1))
            let span = max(drawing.top - drawing.foot, .ulpOfOne)
            func x(_ i: Int) -> CGFloat { plot.minX + (CGFloat(i) + 0.5) * pitch }
            func y(_ v: Double) -> CGFloat { plot.maxY - plot.height * CGFloat((min(max(v, drawing.foot), drawing.top) - drawing.foot) / span) }
            func across(_ at: Double) -> Path { Path { $0.move(to: CGPoint(x: plot.minX, y: y(at))); $0.addLine(to: CGPoint(x: plot.maxX, y: y(at))) } }

            if let band = drawing.band {
                let up = y(min(band.upperBound, drawing.top)), down = y(max(band.lowerBound, drawing.foot))
                context.fill(Path(CGRect(x: plot.minX, y: up, width: plot.width, height: down - up)), with: .color(look.palette.text.color.opacity(0.09)))
                for end in [band.lowerBound, band.upperBound] where end > drawing.foot && end < drawing.top {
                    context.stroke(across(end), with: .color(look.palette.outline.color), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                }
            }
            for tick in drawing.yTicks {
                context.stroke(across(tick.at), with: .color(chart.grid), style: chart.gridStroke)
                context.draw(words(tick.words), at: CGPoint(x: box.width, y: y(tick.at)), anchor: .trailing)
            }
            var edge = -CGFloat.infinity
            for tick in drawing.xTicks {
                let text = words(tick.words)
                let wide = text.measure(in: box).width
                // The first and last dates stand inside the chart's ends; one that would run into the date before is left out.
                let left = min(max(x(tick.at) - wide / 2, 0), max(plot.maxX - wide, 0))
                guard left > edge + Space.xs else { continue }
                edge = left + wide
                context.draw(text, at: CGPoint(x: left, y: box.height), anchor: .bottomLeading)
            }
            if let picked = drawing.picked {
                context.stroke(
                    Path { $0.move(to: CGPoint(x: x(picked), y: plot.minY)); $0.addLine(to: CGPoint(x: x(picked), y: plot.maxY)) },
                    with: .color(look.palette.outline.color), lineWidth: 1)
            }

            // Two thirds of a bucket, so a gap always shows between bars.
            let wide = min(pitch * 0.66, 28)
            func bars(pale: Bool) -> Path { Path { path in
                for bar in drawing.bars where bar.y > drawing.foot && bar.pale == pale {
                    let top = y(bar.y)
                    let radius = min(chart.barCorner, wide / 2, plot.maxY - top)
                    path.addPath(
                        UnevenRoundedRectangle(topLeadingRadius: radius, topTrailingRadius: radius)
                            .path(in: CGRect(x: x(bar.x) - wide / 2, y: top, width: wide, height: plot.maxY - top)))
                }
            } }
            context.fill(bars(pale: false), with: .color(drawing.barInk))
            context.fill(bars(pale: true), with: .color(drawing.barInk.opacity(0.45)))

            for one in drawing.lines {
                let points = one.points.map { CGPoint(x: x($0.x), y: y($0.y)) }
                let path = Self.path(points, chart.join)
                if one.filled, let first = points.first, let last = points.last {
                    var wash = path
                    wash.addLine(to: CGPoint(x: last.x, y: plot.maxY))
                    wash.addLine(to: CGPoint(x: first.x, y: plot.maxY))
                    wash.closeSubpath()
                    context.fill(
                        wash, with: .linearGradient(
                            Gradient(colors: [one.ink.opacity(0.32), one.ink.opacity(0.03)]), startPoint: CGPoint(x: 0, y: plot.minY),
                            endPoint: CGPoint(x: 0, y: plot.maxY)))
                }
                context.stroke(path, with: .color(one.ink), style: StrokeStyle(lineWidth: one.width, lineCap: .round, lineJoin: .round, dash: one.dash))
                if one.dots > 0 {
                    let dots = Path { dots in
                        for p in points {
                            let square = CGRect(x: p.x - one.dots / 2, y: p.y - one.dots / 2, width: one.dots, height: one.dots)
                            if chart.point == .square { dots.addRect(square) } else { dots.addEllipse(in: square) }
                        }
                    }
                    if one.hollow { context.stroke(dots, with: .color(one.ink), lineWidth: 1.5) } else { context.fill(dots, with: .color(one.ink)) }
                }
            }
            if let rule = drawing.rule {
                context.stroke(across(rule), with: .color(look.palette.text.color.opacity(0.7)), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
            }
        }
        .id(size)
    }

    /// Straight, stepped, or a monotone cubic: a curve that never rises above or dips below the values it joins.
    static func path(_ p: [CGPoint], _ join: ChartLook.Join) -> Path {
        Path { path in
            guard let first = p.first else { return }
            path.move(to: first)
            switch join {
            case .straight: path.addLines(p)
            case .stepped:
                for (a, b) in zip(p, p.dropFirst()) {
                    let middle = (a.x + b.x) / 2
                    path.addLine(to: CGPoint(x: middle, y: a.y))
                    path.addLine(to: CGPoint(x: middle, y: b.y))
                    path.addLine(to: b)
                }
            case .curved:
                guard p.count > 1 else { return }
                let slope = zip(p, p.dropFirst()).map { ($1.y - $0.y) / max($1.x - $0.x, .ulpOfOne) }
                let tangent = p.indices.map { i -> CGFloat in
                    if i == 0 { return slope[0] }
                    if i == p.count - 1 { return slope[i - 1] }
                    let (a, b) = (slope[i - 1], slope[i])
                    return a * b <= 0 ? 0 : 2 * a * b / (a + b)
                }
                for i in slope.indices {
                    let third = (p[i + 1].x - p[i].x) / 3
                    path.addCurve(
                        to: p[i + 1], control1: CGPoint(x: p[i].x + third, y: p[i].y + tangent[i] * third),
                        control2: CGPoint(x: p[i + 1].x - third, y: p[i + 1].y - tangent[i + 1] * third))
                }
            }
        }
    }
}
