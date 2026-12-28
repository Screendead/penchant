import Engine
import Kit
import Store
import SwiftUI

/// One band of the year dial: a value a day, 1 January first.
struct YearRing {
    let daily: [Double]
    let color: Color
    /// The day's value that reaches the band's full depth; nil: the ring's own heavy days.
    var full: Double?
    /// How much of the band's depth the strokes may take.
    var reach: Double = 1
    /// A soft wash of the week around each day under the strokes, so the year's shape reads before its days do.
    var wash = true
}

extension EnvironmentValues {
    /// How much of a year's dial is drawn, round from January.
    @Entry var yearDrawn: Double = 1
}

/// A share of the circle, round from the top, past the frame's corners.
private struct Turn: Shape {
    var share: Double
    var animatableData: Double {
        get { share }
        set { share = newValue }
    }

    func path(in rect: CGRect) -> Path {
        if share >= 1 { return Path(rect) }
        return Path { path in
            let centre = CGPoint(x: rect.midX, y: rect.midY)
            path.move(to: centre)
            path.addArc(center: centre, radius: rect.width, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * share), clockwise: false)
        }
    }
}

/// The year as one turn of a dial, read like the Day Dial: January at the top, months as spokes, each day a stroke in
/// from the rim as long as that day was heavy against the ring's own heavy days. Rings nest, the oldest habit outside.
struct YearDial<Centre: View>: View {
    let summary: YearSummary
    var rings: [YearRing] = []
    /// A measure through the year in ink, as (day of the year, 0 to 1), oldest first: 1 sits near the rim.
    var trace: [(day: Int, value: Double)] = []
    var busiest: Int?
    var quietest: Int?
    var mark: Color?
    let label: String
    @ViewBuilder let centre: () -> Centre
    @Environment(\.look) private var look
    @Environment(\.yearDrawn) private var drawn
    @Environment(JournalModel.self) private var journal

    static var labelGap: CGFloat { 18 }

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let rim = side / 2 - Self.labelGap - 6
            let hub = rim * (rings.count > 1 ? 0.34 : 0.5)
            let letters = (1...12).map { YearWords.monthLetter($0, journal: journal) }
            ZStack {
                Canvas { context, size in draw(&context, size: size, letters: letters) }
                    .mask { Turn(share: drawn).fill(.black) }
                    .accessibilityHidden(true)
                centre()
                    .frame(width: hub * 1.7, height: hub * 1.7)
                    .minimumScaleFactor(0.4)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: 360)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }

    private var dayCount: Double { Double(summary.dayCount) }

    private func angle(_ day: Double) -> Angle { .radians(-.pi / 2 + 2 * .pi * day / dayCount) }

    private func point(_ angle: Angle, _ r: CGFloat, _ c: CGPoint) -> CGPoint {
        CGPoint(x: c.x + cos(angle.radians) * r, y: c.y + sin(angle.radians) * r)
    }

    private func monthStart(_ month: Int) -> Int {
        month == 13 ? summary.dayCount : summary.index(DayKey(year: summary.year, month: month, day: 1)!)
    }

    /// Strokes scale to the 95th percentile of the ring's logged days, so one outsized day doesn't flatten the rest.
    private static func scale(_ daily: [Double]) -> Double {
        let logged = daily.filter { $0 > 0 }.sorted()
        guard !logged.isEmpty else { return 1 }
        return logged[min(logged.count - 1, Int(Double(logged.count) * 0.95))]
    }

    private func draw(_ context: inout GraphicsContext, size: CGSize, letters: [String]) {
        let palette = look.palette
        let ink = palette.text.color
        let spoke = palette.spoke.color
        let ground = palette.bg.color
        let c = CGPoint(x: size.width / 2, y: size.height / 2)
        let rim = min(size.width, size.height) / 2 - Self.labelGap - 6
        let hub = rim * (rings.count > 1 ? 0.34 : 0.5)
        let startDay = summary.index(summary.start)
        let endDay = summary.index(summary.end)

        // Spokes: quarters heavier, as 00, 06, 12 and 18 are on the Day Dial.
        for m in 1...12 {
            let a = angle(Double(monthStart(m)))
            let major = (m - 1) % 3 == 0
            var line = Path()
            line.move(to: point(a, hub * (major ? 0.82 : 0.92), c))
            line.addLine(to: point(a, rim, c))
            context.stroke(line, with: .color(spoke.opacity(major ? 1 : 0.45)), lineWidth: major ? 1.4 : 0.8)
        }

        // The rim, drawn through the span and faint where the journal had not begun or the year has not happened yet.
        context.stroke(
            Path(ellipseIn: CGRect(x: c.x - rim, y: c.y - rim, width: rim * 2, height: rim * 2)),
            with: .color(palette.line.color), lineWidth: 1)
        if endDay > startDay {
            var span = Path()
            span.addArc(
                center: c, radius: rim, startAngle: angle(Double(startDay)), endAngle: angle(Double(endDay)), clockwise: false)
            context.stroke(span, with: .color(spoke.opacity(0.6)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
        }

        // The rings, each a band in from the rim.
        let band = (rim - hub - 6) / CGFloat(max(1, rings.count))
        let tick = max(1.1, min(2.2, 2 * .pi * rim / CGFloat(dayCount) * 0.55))
        for (i, ring) in rings.enumerated() {
            let outer = rim - 4 - CGFloat(i) * band
            let depth = (band - (rings.count > 1 ? 4 : 0)) * CGFloat(ring.reach)
            let scale = ring.full ?? Self.scale(ring.daily)
            if ring.wash, endDay - startDay > 1 {
                var ribbon = Path()
                for d in startDay..<endDay {
                    let window = max(startDay, d - 3)...min(endDay - 1, d + 3)
                    let mean = window.reduce(0) { $0 + ring.daily[$1] } / Double(window.count)
                    let p = point(angle(Double(d) + 0.5), outer - depth * CGFloat(min(1, mean / scale)), c)
                    if d == startDay { ribbon.move(to: p) } else { ribbon.addLine(to: p) }
                }
                ribbon.addArc(
                    center: c, radius: outer, startAngle: angle(Double(endDay) - 0.5),
                    endAngle: angle(Double(startDay) + 0.5), clockwise: true)
                ribbon.closeSubpath()
                context.fill(ribbon, with: .color(ring.color.opacity(0.16)))
            }
            var strokes = Path()
            for d in startDay..<endDay where ring.daily[d] > 0 {
                let a = angle(Double(d) + 0.5)
                let length = max(tick, depth * CGFloat(min(1, ring.daily[d] / scale)))
                strokes.move(to: point(a, outer, c))
                strokes.addLine(to: point(a, outer - length, c))
            }
            context.stroke(strokes, with: .color(ring.color), style: StrokeStyle(lineWidth: tick, lineCap: .round))
        }

        // Busiest month filled, quietest hollow, just outside the rim.
        for (month, filled) in [(busiest, true), (quietest, false)] {
            guard let month else { continue }
            let from = max(Double(monthStart(month)) + 2, Double(startDay))
            let to = min(Double(monthStart(month + 1)) - 2, Double(endDay) - 1)
            guard to > from else { continue }
            var arc = Path()
            arc.addArc(center: c, radius: rim + 7, startAngle: angle(from), endAngle: angle(to), clockwise: false)
            context.stroke(arc, with: .color(mark ?? ink), style: StrokeStyle(lineWidth: 6, lineCap: .round))
            if !filled { context.stroke(arc, with: .color(ground), style: StrokeStyle(lineWidth: 3, lineCap: .round)) }
        }

        // The trace: a line through its points, each a dot with a halo.
        let points = trace.map { point(angle(Double($0.day) + 0.5), rim - 10 - CGFloat(1 - $0.value) * (rim - hub) * 0.5, c) }
        if points.count > 1 {
            var line = Path()
            line.addLines(points)
            context.stroke(line, with: .color(ink), style: StrokeStyle(lineWidth: 1.6, lineJoin: .round))
        }
        for p in points {
            context.fill(Path(ellipseIn: CGRect(x: p.x - 4.2, y: p.y - 4.2, width: 8.4, height: 8.4)), with: .color(ground))
            context.fill(Path(ellipseIn: CGRect(x: p.x - 2.8, y: p.y - 2.8, width: 5.6, height: 5.6)), with: .color(ink))
        }

        // Where the year has reached, as the Day Dial's hand tip.
        if summary.running {
            let tip = point(angle(Double(endDay)), rim, c)
            let dot = Path(ellipseIn: CGRect(x: tip.x - 5, y: tip.y - 5, width: 10, height: 10))
            context.fill(dot, with: .color(ground))
            context.stroke(dot, with: .color(ink), lineWidth: 2)
        }

        // Month letters outside the rim, centred on each month.
        for m in 1...12 {
            let mid = Double(monthStart(m) + monthStart(m + 1)) / 2
            let letter = Text(letters[m - 1]).font(look.font(TypeScale.dialNumeral))
                .foregroundColor(palette.muted.color)
            context.draw(letter, at: point(angle(mid), rim + Self.labelGap, c))
        }
    }
}
