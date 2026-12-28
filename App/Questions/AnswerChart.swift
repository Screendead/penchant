import CoachPhone
import Engine
import Kit
import Store
import SwiftUI

/// A counted answer as a chart: one value a day, week, month, year, hour or weekday, or a few named things side by side.
/// It holds what the query gave, so the words follow the phone's own language and today.
struct AnswerChart: Codable, Equatable, Sendable {
    enum Across: String, Codable, Sendable { case day, week, month, year, hour, weekday, named }

    struct Series: Codable, Equatable, Sendable {
        var name: String
        var values: [Double?]
    }

    var across: Across
    /// As the query wrote them, in order: "2026-12-08", "2026-12", "21", "5", "Wine".
    var points: [String]
    var series: [Series]

    static let mostRows = 500
    static let mostNamed = 12
    static let mostSeries = 6

    /// Nil where the rows are not one value for each of a run of times: those stay a table. `named`: the reply asked for a
    /// chart, so rows by name are drawn too.
    static func of(_ table: QueryTable, named: Bool) -> AnswerChart? {
        let columns = table.columns
        guard (2...mostRows).contains(table.rows.count), columns.count > 1, Set(columns).count == columns.count,
            table.rows.allSatisfy({ $0.count == columns.count })
        else { return nil }
        func cells(_ c: Int) -> [QueryCell] { table.rows.map { $0[c] } }
        func numbers(_ c: Int) -> Bool {
            let all = cells(c)
            return all.contains { $0.number != nil } && all.allSatisfy { $0 == .null || $0.number != nil }
        }
        var x: (column: Int, across: Across, keys: [String])?
        for c in columns.indices {
            if let (across, keys) = times(cells(c), column: columns[c]) {
                x = (c, across, keys)
                break
            }
        }
        if x == nil, named, table.rows.count <= mostNamed,
            let c = columns.indices.first(where: { c in cells(c).allSatisfy { if case .text = $0 { true } else { false } } })
        {
            x = (c, .named, cells(c).map { if case .text(let t) = $0 { t } else { "" } })
        }
        guard let x else { return nil }
        let rest = columns.indices.filter { $0 != x.column }
        let counted = rest.filter(numbers), worded = rest.filter { !numbers($0) }
        let order = x.across == .named ? unique(x.keys) : Set(x.keys).sorted { sortKey($0) < sortKey($1) }
        guard order.count > 1 else { return nil }
        let place = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
        var series: [Series] = []
        if worded.isEmpty, (1...4).contains(counted.count) {
            guard order.count == x.keys.count else { return nil }
            series = counted.map { c in
                var values = [Double?](repeating: nil, count: order.count)
                for (row, key) in x.keys.enumerated() { values[place[key]!] = table.rows[row][c].number }
                return Series(name: AnswerCells.heading(columns[c]), values: values)
            }
        } else if worded.count == 1, counted.count == 1 {
            // A row a habit a day: a line each.
            for (row, key) in x.keys.enumerated() {
                guard case .text(let name) = table.rows[row][worded[0]] else { return nil }
                if !series.contains(where: { $0.name == name }) {
                    series.append(Series(name: name, values: Array(repeating: nil, count: order.count)))
                }
                let i = series.firstIndex { $0.name == name }!
                guard series[i].values[place[key]!] == nil else { return nil }
                series[i].values[place[key]!] = table.rows[row][counted[0]].number
            }
        }
        guard !series.isEmpty, series.count <= mostSeries else { return nil }
        return AnswerChart(across: x.across, points: order, series: series)
    }

    private static func unique(_ keys: [String]) -> [String] { keys.reduce(into: []) { if !$0.contains($1) { $0.append($1) } } }

    private static func sortKey(_ key: String) -> String { String(repeating: "0", count: max(0, 10 - key.count)) + key }

    /// The column as times, when every cell in it is one.
    private static func times(_ cells: [QueryCell], column: String) -> (Across, [String])? {
        let name = column.lowercased()
        let texts = cells.compactMap { c -> String? in
            switch c {
            case .text(let t): t
            case .int(let n): String(n)
            case .real(let r) where r == r.rounded() && abs(r) < 1e6: String(Int(r))
            default: nil
            }
        }
        guard texts.count == cells.count else { return nil }
        let days = texts.compactMap(DayKey.init(parsing:))
        if days.count == texts.count {
            return (name.contains("week") && days.allSatisfy { $0.weekdayIndex == 0 } ? .week : .day, texts)
        }
        if texts.allSatisfy({ $0.count == 7 && DayKey(parsing: $0 + "-01") != nil }) { return (.month, texts) }
        let whole = texts.compactMap { Int($0) }
        guard whole.count == texts.count else { return nil }
        let plain = whole.map(String.init)
        if name.hasSuffix("weekday"), whole.allSatisfy({ (1...7).contains($0) }) { return (.weekday, plain) }
        if name.hasSuffix("hour"), whole.allSatisfy({ (0...23).contains($0) }) { return (.hour, plain) }
        if name.hasSuffix("year"), whole.allSatisfy({ (1000...9999).contains($0) }) { return (.year, plain) }
        return nil
    }
}

extension QueryCell {
    fileprivate var number: Double? {
        switch self {
        case .int(let n): Double(n)
        case .real(let r) where r.isFinite: r
        default: nil
        }
    }
}

/// The chart, a touch naming what it holds there and, on a day, offering that day.
struct AnswerChartView: View {
    let chart: AnswerChart
    @State private var picked: Int?
    @Environment(\.look) private var look
    @Environment(JournalModel.self) private var journal
    @Environment(ConversationModel.self) private var conversation

    var body: some View {
        CoachCard {
            if chart.series.count > 1 { names }
            Text(picked.map(words) ?? " ").type(TypeScale.bodyL).accessibilityHidden(true)
            ChartCanvas(drawing: drawing, height: 180, dragged: { picked = $0 }, tapped: { picked = $0 })
            if let picked, chart.across == .day, let day = DayKey(parsing: chart.points[picked]) {
                QuietButton("Open \(journal.dayWords(day))") { conversation.open(.day(day)) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(summary)
        .accessibilityValue(picked.map(words) ?? "")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: picked = min(chart.points.count - 1, (picked ?? -1) + 1)
            case .decrement: picked = max(0, (picked ?? chart.points.count) - 1)
            @unknown default: break
            }
        }
    }

    private var names: some View {
        WordFlow(spacing: Space.m) {
            ForEach(chart.series.indices, id: \.self) { i in
                HStack(spacing: Space.xxs) {
                    look.dot.fill(ink(i)).frame(width: 10, height: 10)
                    Text(chart.series[i].name).type(TypeScale.bodyS)
                }
            }
        }
    }

    /// One series as bars, unless it runs long; several as a line each.
    private var drawing: ChartDrawing {
        let values = chart.series.flatMap { $0.values.compactMap { $0 } }
        let top = max((values.max() ?? 0) * 1.1, 1), foot = min((values.min() ?? 0) * 1.1, 0), count = chart.points.count
        var out = ChartDrawing(buckets: count, top: top, foot: foot)
        out.picked = picked
        out.yTicks = ChartDrawing.ticks(foot, top) { Comparison.number($0) }
        let shown = chart.across == .hour ? chart.points.indices.filter { (Int(chart.points[$0]) ?? 0) % 6 == 0 }
            : count <= 7 ? Array(chart.points.indices) : [0, (count - 1) / 2, count - 1]
        out.xTicks = shown.map { .init(at: $0, words: axis($0)) }
        let line = chart.series.count > 1 || (count > 31 && [.day, .week, .month].contains(chart.across))
        for (i, series) in chart.series.enumerated() {
            let points = series.values.enumerated().compactMap { x, v in v.map { ChartDrawing.Bar(x: x, y: $0) } }
            if line {
                out.lines.append(.init(points: points, ink: ink(i), width: look.chartLook.lineWidth, dots: count <= 31 ? 6 : 0))
            } else {
                out.bars = points
                out.barInk = ink(i)
            }
        }
        return out
    }

    private func ink(_ i: Int) -> Color {
        if let habit = journal.habits.first(where: { $0.name == chart.series[i].name }) { return look.habitInk(slot: journal.slot(of: habit.id)) }
        return chart.series.count == 1 ? look.chartLook.line : look.habitInk(slot: i)
    }

    private func axis(_ i: Int) -> String {
        let key = chart.points[i]
        switch chart.across {
        case .day, .week: return DayKey(parsing: key).map(journal.chartDay) ?? key
        case .month: return String(AnswerCells(journal: journal).words(.text(key), column: "").prefix(count <= 12 ? 3 : 8))
        case .weekday: return String((Int(key).map { TrendsWords.weekdays[$0 - 1] } ?? key).prefix(3))
        case .hour: return key.count == 1 ? "0" + key : key
        case .year, .named: return key
        }
    }

    private var count: Int { chart.points.count }

    private func full(_ i: Int) -> String {
        let key = chart.points[i], cells = AnswerCells(journal: journal)
        switch chart.across {
        case .day, .month: return cells.words(.text(key), column: "")
        case .week: return "Week of \(cells.words(.text(key), column: ""))"
        case .weekday: return Int(key).map { TrendsWords.weekdays[$0 - 1] } ?? key
        case .hour: return Int(key).map(WeekWords.hour) ?? key
        case .year, .named: return key
        }
    }

    private func words(_ i: Int) -> String {
        let values = chart.series.map { s in
            let value = s.values[i].map { journal.number(($0 * 100).rounded() / 100) } ?? "none"
            return chart.series.count == 1 ? value : "\(s.name) \(value)"
        }
        return "\(full(i)): \(values.joined(separator: ", "))"
    }

    private var summary: String {
        "A chart from \(full(0)) to \(full(count - 1)). " + chart.series.map { s in
            let known = s.values.indices.filter { s.values[$0] != nil }
            guard let high = known.max(by: { s.values[$0]! < s.values[$1]! }) else { return "\(s.name): none." }
            return "\(s.name): most \(journal.number(s.values[high]!)) at \(full(high))."
        }.joined(separator: " ")
    }
}

/// The query a counted answer came from, for checking exactly what was counted.
struct ShownQuery: View {
    let sql: String
    @State private var shown = false
    @Environment(\.look) private var look

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            QuietButton(shown ? "Hide query" : "Show query") { withAnimation(look.change()) { shown.toggle() } }
            if shown {
                Text(sql).type(TypeScale.monoS).textSelection(.enabled)
                    .padding(Space.s)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(look.palette.surface.color, in: RoundedRectangle(cornerRadius: look.corner(Radius.tile)))
            }
        }
    }
}
