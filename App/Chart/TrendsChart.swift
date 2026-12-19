import Charts
import Engine
import Kit
import Store
import SwiftUI

// Owner 8. The Trends chart component and its place in a reply. Every mark and the caption come from the engine's
// figure functions; the model names a spec and never a number. No tap target until Trends exists (M5).

extension JournalModel {
    func chartFigures(_ spec: ChartSpec) -> ChartFigures {
        let book = FigureBook(
            days: JournalDays(
                dayModel: days, habits: habits.map(HabitInfo.init(habit:)), uses: entries.map(HabitUse.init(entry:))),
            habits: habits.map(FigureHabit.init(habit:)), today: days.day(containing: clock()))
        return ChartFigures(spec, book: book, locale: locale)
    }

    func chartDay(_ day: DayKey) -> String {
        var style = Date.FormatStyle(locale: locale, timeZone: timeZone).day().month(.abbreviated)
        style.calendar = Calendar(identifier: .gregorian)
        return days.start(of: day).addingTimeInterval(12 * 3600).formatted(style)
    }
}

/// The chart reply: a label, one large figure, the comparison line, one chart.
struct ChartBlock: View {
    let spec: ChartSpec
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    var body: some View {
        let figures = journal.chartFigures(spec)
        CoachCard {
            Text(figures.label).type(TypeScale.bodyL).foregroundStyle(look.palette.muted.color)
            Text(figures.figure).type(TypeScale.displayM)
            if let line = figures.comparison?.line {
                Text(line).type(TypeScale.bodyL)
            }
            ChartMarks(figures: figures)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(figures.summary)
    }
}

struct TrendsChart: View {
    let spec: ChartSpec
    @Environment(JournalModel.self) private var journal

    var body: some View {
        let figures = journal.chartFigures(spec)
        ChartMarks(figures: figures).accessibilityElement(children: .ignore).accessibilityLabel(figures.summary)
    }
}

/// Bars for each bucket, hour or weekday of the first series with its average as a line over them, and a compared
/// series as a dashed line in its own habit's ink.
struct ChartMarks: View {
    let figures: ChartFigures
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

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
            Text("Nothing logged in this range.").type(TypeScale.bodyL).foregroundStyle(look.palette.muted.color)
                .frame(maxWidth: .infinity, minHeight: 120)
        } else {
            VStack(alignment: .leading, spacing: Space.s) { chartView(chart); legend(chart) }
        }
    }

    @ViewBuilder private func legend(_ chart: ChartLook) -> some View {
        if figures.series.count > 1 {
            HStack(spacing: Space.l) {
                ForEach(figures.series.indices, id: \.self) { i in
                    Text(figures.series[i].name).type(chart.axis).foregroundStyle(ink(i))
                }
            }
        }
    }

    private func chartView(_ chart: ChartLook) -> some View {
            Chart(marks) { mark in
                if mark.series == 0 {
                    BarMark(x: .value("When", mark.x), y: .value("Amount", mark.value))
                        .foregroundStyle(ink(0).opacity(mark.average == nil ? 1 : 0.35))
                        .cornerRadius(chart.barCorner)
                    if let average = mark.average {
                        LineMark(
                            x: .value("When", mark.x), y: .value("Average", average), series: .value("Line", "0"))
                            .foregroundStyle(ink(0))
                            .lineStyle(StrokeStyle(lineWidth: chart.lineWidth))
                            .interpolationMethod(chart.interpolation)
                    }
                } else {
                    LineMark(
                        x: .value("When", mark.x), y: .value("Amount", mark.average ?? mark.value),
                        series: .value("Line", "\(mark.series)"))
                        .foregroundStyle(ink(mark.series))
                        .lineStyle(StrokeStyle(lineWidth: chart.lineWidth, dash: [4, 3]))
                        .interpolationMethod(chart.interpolation)
                }
            }
            .chartXAxis {
                AxisMarks(values: xTicks) { value in
                    AxisGridLine(stroke: chart.gridStroke).foregroundStyle(chart.grid)
                    AxisValueLabel {
                        if let x = value.as(Int.self) {
                            Text(xLabel(x)).type(chart.axis).foregroundStyle(chart.axisInk)
                        }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { value in
                    AxisGridLine(stroke: chart.gridStroke).foregroundStyle(chart.grid)
                    AxisValueLabel {
                        if let y = value.as(Double.self) {
                            Text(Comparison.number(y)).type(chart.axis).foregroundStyle(chart.axisInk)
                        }
                    }
                }
            }
            .chartXScale(domain: -1...max(1, xCount))
            .chartLegend(.hidden)
            .frame(height: 160)
    }

    private var marks: [Mark] {
        figures.series.enumerated().flatMap { i, s in
            s.values.indices.map { x in
                Mark(
                    id: "\(i)-\(x)", series: i, x: x, value: s.values[x],
                    average: s.average.isEmpty ? nil : s.average[x])
            }
        }
    }

    private func ink(_ series: Int) -> Color {
        guard let id = figures.series[series].habitID else { return look.chartLook.line }
        return look.habitInk(slot: journal.slot(of: id))
    }

    private var xCount: Int { figures.series.first?.values.count ?? 0 }

    private var xTicks: [Int] {
        let count = xCount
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
