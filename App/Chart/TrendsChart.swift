import Charts
import Engine
import Kit
import Store
import SwiftUI

// Owner 8. The Trends chart component and its place in a reply. Every mark and the caption come from the engine's
// figure functions; the model names a spec and never a number. No tap target until Trends exists (M5).

/// What a chart reads beyond the live window: entries from the first day its figures need, and mood and weight as
/// one value a day.
struct ChartHistory {
    var entries: [Entry]
    var moods: [DayValue]
    var weights: [DayValue]
}

extension JournalModel {
    /// From `history` once read, else from the live window alone.
    func chartFigures(_ spec: ChartSpec, history: ChartHistory? = nil, units: MassUnits = .kilograms) -> ChartFigures {
        let entries = history?.entries ?? self.entries
        let book = FigureBook(
            days: JournalDays(
                dayModel: days, habits: habits.map(HabitInfo.init(habit:)), uses: entries.map(HabitUse.init(entry:))),
            habits: habits.map(FigureHabit.init(habit:)), today: days.day(containing: clock()),
            moods: history?.moods ?? moodDays(records[.moods] ?? []),
            weights: history?.weights ?? weightDays(records[.weighIns] ?? [], units: units))
        return ChartFigures(spec, book: book, locale: locale)
    }

    /// Everything `spec` reads, the journal before the window included: the range, the span before it, and the four
    /// weeks before that the comparison line reads.
    func chartHistory(_ spec: ChartSpec, units: MassUnits) async -> ChartHistory {
        let today = days.day(containing: clock())
        let read: [Entry]
        if let n = spec.rangeDays(today: today) {
            var from = today.adding(days: -(max(1, n) - 1 + 28))
            if spec.comparePrevious, let before = spec.previousRange(today: today) { from = min(from, before.start) }
            read = await entries(from: from)
        } else {
            read = await allEntries()
        }
        let kinds = Set((spec.series + (spec.compare.map { [$0] } ?? [])).map(\.kind))
        let moods = kinds.contains(.mood) ? moodDays(await allRecords(.moods)) : []
        let weights = kinds.contains(.weight) ? weightDays(await allRecords(.weighIns), units: units) : []
        return ChartHistory(entries: read, moods: moods, weights: weights)
    }

    /// Each day's mean pleasantness, -1 to 1, over its logs: a log's is the mean of its known feelings', a word's
    /// own else its family's. "Can't say", a locked log and an unanswered prompt give none.
    func moodDays(_ records: [SealedRecord]) -> [DayValue] {
        let vocabulary = MoodVocabulary.shared
        var byDay: [DayKey: [Double]] = [:]
        for record in records {
            guard let mood = record.mood, case .log(let log)? = mood.content, !log.cantSay else { continue }
            let points = log.feelings.compactMap { f -> Double? in
                if let word = f.word, let w = MoodValence.words[word], w.family == f.family { return w.valence }
                return vocabulary.family(f.family)?.valence
            }
            guard !points.isEmpty else { continue }
            let described = log.span == .today ? log.day.flatMap(DayKey.init(parsing:)) : nil
            let day = described ?? days.day(containing: mood.createdAt.date)
            byDay[day, default: []].append(points.reduce(0, +) / Double(points.count))
        }
        return byDay.keys.sorted().map { DayValue(day: $0, value: byDay[$0]!.reduce(0, +) / Double(byDay[$0]!.count)) }
    }

    /// Each day's mean weigh-in in the person's units.
    func weightDays(_ records: [SealedRecord], units: MassUnits) -> [DayValue] {
        var byDay: [DayKey: [Double]] = [:]
        for record in records {
            guard let w = record.weighIn else { continue }
            let at = Date(timeIntervalSince1970: Double(w.atMs) / 1000)
            byDay[days.day(containing: at), default: []].append(units == .pounds ? w.kg / 0.45359237 : w.kg)
        }
        return byDay.keys.sorted().map { DayValue(day: $0, value: byDay[$0]!.reduce(0, +) / Double(byDay[$0]!.count)) }
    }

    func chartDay(_ day: DayKey) -> String {
        var style = Date.FormatStyle(locale: locale, timeZone: timeZone).day().month(.abbreviated)
        style.calendar = Calendar(identifier: .gregorian)
        return days.start(of: day).addingTimeInterval(12 * 3600).formatted(style)
    }
}

/// Each word's pleasantness as `mood-vocabulary.json` holds it; `MoodVocabulary.Word` does not carry it.
private enum MoodValence {
    struct Word: Decodable {
        let id: String
        let family: String
        let valence: Double?
    }
    private struct File: Decodable { let words: [Word] }

    static let words: [String: (family: String, valence: Double)] = {
        let file = try? JSONDecoder().decode(File.self, from: MoodVocabulary.shared.json)
        return Dictionary(
            (file?.words ?? []).compactMap { w in w.valence.map { (w.id, (w.family, $0)) } },
            uniquingKeysWith: { a, _ in a })
    }()
}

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

    var body: some View {
        ChartReading(spec: spec) { figures, whole in
            CoachCard {
                Text(figures.label).type(TypeScale.bodyL).foregroundStyle(look.palette.muted.color)
                if !figures.figure.isEmpty {
                    Text(figures.figure).type(TypeScale.displayM)
                }
                if let before = figures.previousFigure, let name = figures.series.last(where: \.previous)?.name {
                    Text("\(name): \(before)").type(TypeScale.bodyL).foregroundStyle(look.palette.muted.color)
                }
                if let line = figures.comparison?.line {
                    Text(line).type(TypeScale.bodyL)
                }
                if whole, let snapshot = spec.snapshot, figures.changed(since: snapshot) {
                    Text(snapshot.figure.isEmpty ? "Updated since this reply" : "Updated since this reply. Was \(snapshot.figure).")
                        .type(TypeScale.bodyS).foregroundStyle(look.palette.muted.color)
                }
                ChartMarks(figures: figures, spec: spec)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(figures.summary)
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
/// series as a dashed line in its own ink, and the span before as a dashed line in the muted ink. Mood and weight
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
                    .lineStyle(StrokeStyle(lineWidth: chart.lineWidth, dash: mark.series == 0 ? [] : [4, 3]))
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
                        Text(xLabel(x)).type(chart.axis).foregroundStyle(chart.axisInk)
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: yTicks) { value in
                AxisGridLine(stroke: chart.gridStroke).foregroundStyle(chart.grid)
                AxisValueLabel {
                    if let y = value.as(Double.self) {
                        Text(yLabel(y)).type(chart.axis).foregroundStyle(chart.axisInk)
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
