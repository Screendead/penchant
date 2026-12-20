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
    }

    var body: some View {
        let units = settings?.units ?? .kilograms
        content(journal.chartFigures(spec, history: history, units: units), history != nil)
            .task(
                id: Key(
                    spec: spec, units: units, entries: journal.entries.count, last: journal.entries.last?.id,
                    moods: journal.records[.moods]?.count ?? 0, weights: journal.records[.weighIns]?.count ?? 0)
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

struct TrendsChart: View {
    let spec: ChartSpec

    var body: some View {
        ChartReading(spec: spec) { figures, _ in
            ChartMarks(figures: figures, spec: spec).accessibilityElement(children: .ignore)
                .accessibilityLabel(figures.summary)
        }
    }
}

/// Bars for each bucket, hour or weekday of the first series with its average as a line over them; a compared
/// series as a line in its own ink, and the span before, over the same days, as a dashed line in the muted ink. Mood and weight
/// draw as a line through the buckets that have a value; one on a chart of another scale is drawn to fit that
/// scale's height.
struct ChartMarks: View {
    let figures: ChartFigures
    let spec: ChartSpec
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    private enum Scale { case count, mood, weight }

    private struct Mark: Identifiable {
        let id: String
        let series: Int
        let x: Int
        let value: Double
        let average: Double?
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
        Chart(marks) { mark in
            if mark.series == 0, scale(0) == .count {
                BarMark(x: .value("When", mark.x), y: .value("Amount", mark.value))
                    .foregroundStyle(ink(0).opacity(mark.average == nil ? 1 : 0.35))
                    .cornerRadius(chart.barCorner)
                if let average = mark.average {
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
        .frame(height: 160)
    }

    /// Every bucket of every series, each in the first series' scale; a mood or weight bucket with no value is
    /// left out.
    private var marks: [Mark] {
        figures.series.enumerated().flatMap { i, s in
            s.values.indices.compactMap { x -> Mark? in
                if !s.known.isEmpty, !s.known[x] { return nil }
                return Mark(
                    id: "\(i)-\(x)", series: i, x: x, value: fit(s.values[x], from: i),
                    average: s.average.isEmpty ? nil : fit(s.average[x], from: i))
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
                figures.series[$0].values + figures.series[$0].average
            }.max() ?? 0
            return 0...max(1, top * 1.1)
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
        case .line: return figures.starts.indices.contains(x) ? journal.chartDay(figures.starts[x]) : ""
        }
    }
}
