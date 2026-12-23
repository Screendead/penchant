import Actions
import Charts
import Engine
import Kit
import Store
import SwiftUI

// The Trends chart component and its place in a reply. Every mark and the caption come from the engine's figure
// functions; the model names a spec and never a number. What it reads is in `App/Spine/HistoryReads.swift`.

/// The chart's figures, from the live window on the first frame and from everything the spec reads once that is in.
private struct ChartReading<Content: View>: View {
    let spec: ChartSpec
    @ViewBuilder let content: (ChartFigures, _ whole: Bool) -> Content
    @Environment(JournalModel.self) private var journal
    @Environment(SettingsModel.self) private var settings: SettingsModel?
    @State private var history: ChartHistory?

    private struct Key: Equatable {
        let spec: ChartSpec
        let units: MassUnits
        let entries: Int
        let last: String?
        let moods: Int
        let weights: Int
        let whole: Int
    }

    var body: some View {
        let units = settings?.units ?? .kilograms
        content(journal.chartFigures(spec, history: history, units: units), history != nil)
            .task(
                id: Key(
                    spec: spec, units: units, entries: journal.entries.count, last: journal.entries.last?.id,
                    moods: journal.records[.moods]?.count ?? 0, weights: journal.records[.weighIns]?.count ?? 0,
                    whole: journal.wholeRevision)
            ) {
                let read = await journal.chartHistory(spec, units: units)
                if !Task.isCancelled { history = read }
            }
    }
}

/// The chart reply: a label, one large figure, the comparison line, one chart.
struct ChartBlock: View {
    let spec: ChartSpec
    @Environment(\.look) private var look
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal

    var body: some View {
        ChartReading(spec: spec) { figures, whole in
            CoachCard {
                Text(figures.label).type(TypeScale.bodyL, .muted)
                if !figures.figure.isEmpty {
                    Text(figures.figure).type(TypeScale.displayM)
                }
                if let before = figures.previousFigure, let name = figures.previousLabel {
                    Text("\(name): \(before)").type(TypeScale.bodyL, .muted)
                }
                if let line = figures.comparison?.line {
                    Text(line).type(TypeScale.bodyL)
                }
                if whole, let snapshot = spec.snapshot, figures.changed(since: snapshot) {
                    Text(snapshot.figure.isEmpty ? "Updated since this reply" : "Updated since this reply. Was \(snapshot.figure).")
                        .type(TypeScale.bodyS, .muted)
                }
                ChartMarks(figures: figures, spec: spec)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(figures.summary)
            .accessibilityIdentifier("coach.chart")
            // A habit's or a group's chart opens Trends on what the card drew; mood and weight alone have no Trends.
            .onTapGesture {
                if let selection = TrendsSelection(spec, today: journal.today) { navigator.showTrends(selection) }
            }
            .accessibilityAddTraits(TrendsSelection(spec, today: journal.today) == nil ? [] : .isButton)
        }
    }
}

/// Trends' chart: the marks, a readout of the bucket under the finger, VoiceOver's adjust and audio graph, and a tap
/// on a day's bucket. It draws only the figures it is given, so Trends hands it figures from a complete range.
struct TrendsChart: View {
    let figures: ChartFigures
    let spec: ChartSpec
    /// The habit's own line in each bucket's terms, drawn dashed.
    var rule: Double?
    /// A Health measure per bucket, drawn dashed under the marks on its own scale.
    var under: [Double?] = []
    /// A goal's range, drawn as a wash behind the marks; an infinite end runs to the chart's edge.
    var band: ClosedRange<Double>?
    var readout: (Int) -> BucketReadout? = { _ in nil }
    /// Opens a day bucket's day.
    var open: ((DayKey) -> Void)?
    /// The first day this phone holds whole when the range is partial; buckets before it draw nothing.
    var heldFrom: DayKey?
    @State private var picked: Int?
    @Environment(JournalModel.self) private var journal

    var body: some View {
        let words = picked.flatMap(readout)
        VStack(alignment: .leading, spacing: Space.xs) {
            VStack(alignment: .leading, spacing: 0) {
                Text(words.map { "\($0.when) · \($0.amount)" } ?? " ").type(TypeScale.bodyL)
                if let late = words?.late { Text(late).type(TypeScale.bodyS, .muted) }
            }
            .accessibilityHidden(true)
            ChartMarks(
                figures: figures, spec: spec, rule: rule, under: under, band: band, heldFrom: heldFrom,
                picked: figures.empty ? nil : $picked, tapped: { tap($0) }, height: 200)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(figures.summary)
        .accessibilityValue(words.map { "\($0.when), \($0.amount)" + ($0.late.map { ", \($0)" } ?? "") } ?? "")
        .accessibilityAdjustableAction { direction in
            let count = figures.series.first?.values.count ?? 0
            guard count > 0 else { return }
            switch direction {
            case .increment: picked = min(count - 1, (picked ?? -1) + 1)
            case .decrement: picked = max(0, (picked ?? count) - 1)
            @unknown default: break
            }
        }
        .accessibilityAction(named: "Open this day") { if let picked { tap(picked) } }
        .accessibilityChartDescriptor(
            TrendsAudioGraph(figures: figures, labels: figures.starts.map(journal.chartDay)))
    }

    private func tap(_ bucket: Int) {
        picked = bucket
        guard figures.view == .line, figures.stepDays == 1, figures.starts.indices.contains(bucket) else { return }
        open?(figures.starts[bucket])
    }
}

/// The audio graph VoiceOver plays for Trends' chart: the first series' values over its buckets.
struct TrendsAudioGraph: AXChartDescriptorRepresentable {
    let figures: ChartFigures
    let labels: [String]

    func makeChartDescriptor() -> AXChartDescriptor {
        let values = figures.series.first?.values ?? []
        let names: [String] =
            switch figures.view {
            case .line: values.indices.map { labels.indices.contains($0) ? labels[$0] : "" }
            case .hours: values.indices.map { String(format: "%02d:00", $0) }
            case .weekdays: Array(Calendar(identifier: .gregorian).weekdaySymbols.dropFirst() + ["Sunday"]).prefix(values.count).map { $0 }
            }
        let x = AXCategoricalDataAxisDescriptor(title: "When", categoryOrder: names)
        let top = max(1, values.max() ?? 1)
        let y = AXNumericDataAxisDescriptor(title: "Amount", range: 0...top, gridlinePositions: []) {
            Comparison.number($0)
        }
        let series = AXDataSeriesDescriptor(
            name: figures.series.first?.name ?? "", isContinuous: false,
            dataPoints: values.indices.map { AXDataPoint(x: names[$0], y: values[$0]) })
        return AXChartDescriptor(title: figures.label, summary: figures.summary, xAxis: x, yAxis: y, series: [series])
    }
}

/// Bars for each bucket, hour or weekday of the first series with its average as a line over them; a compared
/// series as a line in its own ink, and the span before, over the same days, as a dashed line in the muted ink. Mood and weight
/// draw as a line through the buckets that have a value; one on a chart of another scale is drawn to fit that
/// scale's height. A rule is the habit's own line, dashed; `under` is a Health measure, dashed beneath the marks and
/// fitted to the chart's height.
struct ChartMarks: View {
    let figures: ChartFigures
    let spec: ChartSpec
    var rule: Double?
    var under: [Double?] = []
    var band: ClosedRange<Double>?
    /// Buckets of a line view that start before this day are left out: the phone does not hold them.
    var heldFrom: DayKey?
    /// The bucket under the finger; nil leaves the chart still.
    var picked: Binding<Int?>?
    var tapped: (Int) -> Void = { _ in }
    var height: CGFloat = 160
    @State private var plotWidth: CGFloat = 340
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    private enum Scale { case count, mood, weight }

    private struct Mark: Identifiable {
        let id: String
        let series: Int
        let x: Int
        let value: Double
        let average: Double?
        var settled = true
    }

    var body: some View {
        let chart = look.chartLook
        if figures.empty {
            Text("Nothing logged in this range.").type(TypeScale.bodyL, .muted)
                .frame(maxWidth: .infinity, minHeight: 120)
        } else {
            VStack(alignment: .leading, spacing: Space.s) { chartView(chart); legend(chart) }
        }
    }

    @ViewBuilder private func legend(_ chart: ChartLook) -> some View {
        if figures.series.count > 1 {
            HStack(spacing: Space.l) {
                ForEach(figures.series.indices, id: \.self) { i in
                    Text(figures.series[i].name).foregroundStyle(ink(i)).type(chart.axis)
                }
            }
        }
    }

    private func chartView(_ chart: ChartLook) -> some View {
        Chart {
            if let band {
                let top = domain(0).upperBound
                RectangleMark(yStart: .value("From", min(band.lowerBound, top)), yEnd: .value("To", min(band.upperBound, top)))
                    .foregroundStyle(look.palette.text.color.opacity(0.09))
                if band.lowerBound > 0 { bandEdge(band.lowerBound) }
                if band.upperBound < top { bandEdge(band.upperBound) }
            }
            ForEach(underMarks, id: \.x) { point in
                LineMark(x: .value("When", point.x), y: .value("Health", point.y), series: .value("Line", "health"))
                    .foregroundStyle(look.palette.muted.color)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [2, 3]))
                    .interpolationMethod(chart.interpolation)
            }
            if let picked = picked?.wrappedValue {
                RuleMark(x: .value("When", picked))
                    .foregroundStyle(look.palette.line.color)
                    .lineStyle(StrokeStyle(lineWidth: 1))
            }
            ForEach(marks) { mark in
                self.mark(mark, chart)
            }
            if let rule, scale(0) == .count {
                RuleMark(y: .value("Line", rule))
                    .foregroundStyle(look.palette.text.color.opacity(0.7))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
            }
        }
        .chartXAxis {
            AxisMarks(values: xTicks) { value in
                AxisGridLine(stroke: chart.gridStroke).foregroundStyle(chart.grid)
                AxisValueLabel {
                    if let x = value.as(Int.self) {
                        Text(xLabel(x)).foregroundStyle(chart.axisInk).type(chart.axis)
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: yTicks) { value in
                AxisGridLine(stroke: chart.gridStroke).foregroundStyle(chart.grid)
                AxisValueLabel {
                    if let y = value.as(Double.self) {
                        Text(yLabel(y)).foregroundStyle(chart.axisInk).type(chart.axis)
                    }
                }
            }
        }
        .chartXScale(domain: -1...max(1, xCount))
        .chartYScale(domain: domain(0))
        .chartLegend(.hidden)
        .chartOverlay { proxy in
            if let picked {
                GeometryReader { geo in
                    Rectangle().fill(.clear).contentShape(Rectangle())
                        .simultaneousGesture(
                            DragGesture(minimumDistance: 10).onChanged { drag in
                                picked.wrappedValue = bucket(at: drag.location, proxy, geo)
                            }
                        )
                        .onTapGesture { location in
                            if let x = bucket(at: location, proxy, geo) { tapped(x) }
                        }
                }
            }
        }
        .frame(height: height)
        .onGeometryChange(for: CGFloat.self) { $0.size.width - 32 } action: { plotWidth = max($0, 1) }
    }

    private func bandEdge(_ y: Double) -> some ChartContent {
        RuleMark(y: .value("Goal", y))
            .foregroundStyle(look.palette.outline.color)
            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
    }

    private func bucket(at location: CGPoint, _ proxy: ChartProxy, _ geo: GeometryProxy) -> Int? {
        guard let frame = proxy.plotFrame, let count = figures.series.first?.values.count, count > 0,
            let x = proxy.value(atX: location.x - geo[frame].minX, as: Double.self)
        else { return nil }
        return min(count - 1, max(0, Int(x.rounded())))
    }

    /// Past this many buckets bars would touch, so the first series is its average as a curve.
    private static var mostBars: Int { 100 }

    /// Two thirds of a bucket, so a gap always shows between bars.
    private var barWidth: CGFloat { max(1.5, min(plotWidth / CGFloat(xCount + 1) * 0.66, 28)) }

    @ChartContentBuilder private func mark(_ mark: Mark, _ chart: ChartLook) -> some ChartContent {
        if mark.series == 0, scale(0) == .count, xCount > Self.mostBars, !mark.settled {
        } else if mark.series == 0, scale(0) == .count, xCount > Self.mostBars {
            let level = mark.average ?? mark.value
            AreaMark(x: .value("When", mark.x), y: .value("Average", level), series: .value("Line", "0"))
                .foregroundStyle(LinearGradient(colors: [ink(0).opacity(0.3), ink(0).opacity(0.03)], startPoint: .top, endPoint: .bottom))
                .interpolationMethod(chart.interpolation)
            LineMark(x: .value("When", mark.x), y: .value("Average", level), series: .value("Line", "0"))
                .foregroundStyle(ink(0))
                .lineStyle(StrokeStyle(lineWidth: chart.lineWidth))
                .interpolationMethod(chart.interpolation)
        } else if mark.series == 0, scale(0) == .count {
            BarMark(x: .value("When", mark.x), y: .value("Amount", mark.value), width: .fixed(barWidth))
                .foregroundStyle(ink(0).opacity(mark.average == nil ? 1 : 0.35))
                .cornerRadius(chart.barCorner)
            if let average = mark.average, mark.settled {
                LineMark(x: .value("When", mark.x), y: .value("Average", average), series: .value("Line", "0"))
                    .foregroundStyle(ink(0))
                    .lineStyle(StrokeStyle(lineWidth: chart.lineWidth))
                    .interpolationMethod(chart.interpolation)
            }
        } else {
            LineMark(
                x: .value("When", mark.x), y: .value("Amount", mark.average ?? mark.value),
                series: .value("Line", "\(mark.series)"))
                .foregroundStyle(ink(mark.series))
                .lineStyle(StrokeStyle(lineWidth: chart.lineWidth, dash: figures.series[mark.series].previous ? [4, 3] : []))
                .interpolationMethod(chart.interpolation)
            if scale(mark.series) != .count {
                PointMark(x: .value("When", mark.x), y: .value("Amount", mark.value))
                    .foregroundStyle(ink(mark.series))
                    .symbolSize(mark.series == 0 ? 24 : 14)
            }
        }
    }

    /// The Health measure fitted to the chart's height, under its marks; buckets without a value are left out.
    private var underMarks: [(x: Int, y: Double)] {
        let known = under.enumerated().compactMap { i, v in v.map { (x: i, y: $0) } }
        guard let lo = known.map(\.y).min(), let hi = known.map(\.y).max() else { return [] }
        let to = domain(0)
        return known.map { p in
            let share = hi > lo ? (p.y - lo) / (hi - lo) : 0.5
            return (p.x, to.lowerBound + (0.1 + 0.8 * share) * (to.upperBound - to.lowerBound))
        }
    }

    /// Every bucket of every series, each in the first series' scale; a mood or weight bucket with no value is
    /// left out.
    private var marks: [Mark] {
        figures.series.enumerated().flatMap { i, s in
            s.values.indices.compactMap { x -> Mark? in
                if !s.known.isEmpty, !s.known[x] { return nil }
                if let heldFrom, figures.view == .line, !s.previous, figures.starts.indices.contains(x),
                    figures.starts[x] < heldFrom
                {
                    return nil
                }
                return Mark(
                    id: "\(i)-\(x)", series: i, x: x, value: fit(s.values[x], from: i),
                    // The trailing average would count the days the phone does not hold as zeros.
                    average: s.average.isEmpty || heldFrom != nil ? nil : fit(s.average[x], from: i),
                    // Its first few average fewer days than its window, and swing with each.
                    settled: x + 1 >= UsageRange.effectiveWindow(
                        UsageRange.defaultWindow(stepDays: figures.stepDays), bucketCount: s.values.count))
            }
        }
    }

    /// The drawn series' kinds in `figures.series` order: the spec's series, its compare, then the span before.
    private var kinds: [ChartSpec.Series.Kind] {
        let drawn = (spec.series + (spec.compare.map { [$0] } ?? [])).map(\.kind)
        return drawn + (spec.comparePrevious ? spec.series.first.map { [$0.kind] } ?? [] : [])
    }

    private func scale(_ series: Int) -> Scale {
        switch series < kinds.count ? kinds[series] : .habit {
        case .mood: .mood
        case .weight: .weight
        case .habit, .category: .count
        }
    }

    private func domain(_ series: Int) -> ClosedRange<Double> {
        let kind = scale(series)
        switch kind {
        case .mood: return -1...1
        case .weight:
            let known = figures.series.indices.filter { scale($0) == .weight }.flatMap { i in
                let s = figures.series[i]
                return s.values.indices.filter { s.known.isEmpty || s.known[$0] }.map { s.values[$0] }
            }
            guard let lo = known.min(), let hi = known.max() else { return 0...1 }
            let pad = max(1, (hi - lo) * 0.2)
            return (lo - pad).rounded(.down)...(hi + pad).rounded(.up)
        case .count:
            let top = figures.series.indices.filter { scale($0) == .count }.flatMap {
                // A curve is the average alone, so the days it smooths do not set its height.
                (xCount > Self.mostBars && !figures.series[$0].average.isEmpty ? [] : figures.series[$0].values) + figures.series[$0].average
            }.max() ?? 0
            let goal = band.map { $0.upperBound.isFinite ? $0.upperBound : $0.lowerBound } ?? 0
            return 0...max(1, max(top, rule ?? 0, goal) * 1.1)
        }
    }

    private func fit(_ value: Double, from series: Int) -> Double {
        guard scale(series) != scale(0) else { return value }
        let from = domain(series)
        let to = domain(0)
        let share = (value - from.lowerBound) / max(from.upperBound - from.lowerBound, .ulpOfOne)
        return to.lowerBound + share * (to.upperBound - to.lowerBound)
    }

    private var yTicks: AxisMarkValues {
        scale(0) == .mood ? .stride(by: 1) : .automatic(desiredCount: 3)
    }

    private func yLabel(_ y: Double) -> String {
        switch scale(0) {
        case .mood: y >= 1 ? "Pleasant" : y <= -1 ? "Unpleasant" : ""
        case .weight, .count: Comparison.number(y)
        }
    }

    private func ink(_ series: Int) -> Color {
        if figures.series[series].previous { return look.palette.muted.color }
        guard let id = figures.series[series].habitID else { return look.chartLook.line }
        return look.habitInk(slot: journal.slot(of: id))
    }

    /// The longest series' bucket count: the span before can hold more buckets than the span so far.
    private var xCount: Int { figures.series.map(\.values.count).max() ?? 0 }

    private var xTicks: [Int] {
        let count = figures.starts.count
        switch figures.view {
        case .hours: return [0, 6, 12, 18]
        case .weekdays: return Array(0..<7)
        case .line: return count <= 1 ? [0] : [0, (count - 1) / 2, count - 1]
        }
    }

    private func xLabel(_ x: Int) -> String {
        switch figures.view {
        case .hours: return String(format: "%02d", x)
        case .weekdays: return ["M", "T", "W", "T", "F", "S", "S"][x]
        case .line: return figures.starts.indices.contains(x) ? dateWords(figures.starts[x]) : ""
        }
    }

    /// "8 Dec" inside one year; "Dec 2024" once the chart reaches into another.
    private func dateWords(_ day: DayKey) -> String {
        guard let first = figures.starts.first, first.year != journal.today.year else { return journal.chartDay(day) }
        var style = Date.FormatStyle(locale: journal.locale, timeZone: journal.timeZone).month(.abbreviated).year()
        style.calendar = Calendar(identifier: .gregorian)
        return journal.days.start(of: day).addingTimeInterval(12 * 3600).formatted(style)
    }
}
