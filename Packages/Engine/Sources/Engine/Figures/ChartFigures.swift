import Foundation
import Store

/// Everything a chart card shows, from its spec and the journal: the label, one large figure, the comparison line,
/// the marks and the sentence VoiceOver reads. Views draw this and compute nothing.
public struct ChartFigures: Hashable, Sendable {
    public struct Series: Hashable, Sendable {
        public let name: String
        /// The habit whose colour it takes; nil for a category, which takes the first of its habits'.
        public let habitID: String?
        /// Per bucket (line), per hour 0 to 23 (hours), or per weekday Monday first (weekdays).
        public let values: [Double]
        /// The trailing average a line view draws over its buckets; empty for the other views.
        public let average: [Double]
    }

    public let view: ChartSpec.View
    public let label: String
    /// The range's total in the series' measure: "52 glasses", "£41.20".
    public let figure: String
    /// `Comparison.line`; nil where the series cannot be compared (mood, weight, nothing logged).
    public let comparison: Comparison?
    /// The first day of each bucket, for a line view.
    public let starts: [DayKey]
    public let stepDays: Int
    public let series: [Series]
    public let summary: String

    /// True when nothing in any series was logged in the range.
    public var empty: Bool { series.allSatisfy { $0.values.allSatisfy { $0 == 0 } } }

    public init(_ spec: ChartSpec, book: FigureBook, locale: Locale = Locale(identifier: "en_GB")) {
        let drawn = spec.series + (spec.compare.map { [$0] } ?? [])
        let range = book.range(spec.rangeDays, drawn)
        let first = spec.series.first
        view = spec.view
        stepDays = range.stepDays
        starts = (0..<range.bucketCount).map(range.bucketStart)
        series = drawn.map { s in
            let uses = book.uses(s)
            let values: [Double]
            var average: [Double] = []
            switch spec.view {
            case .line:
                values = book.figures.bucketTotals(range, uses)
                average = Figures.movingAverage(
                    values,
                    window: UsageRange.effectiveWindow(
                        UsageRange.defaultWindow(stepDays: range.stepDays), bucketCount: values.count))
            case .hours:
                values = book.figures.hourProfile(range, uses).hours
            case .weekdays:
                values = book.figures.weekdayHours(range, uses).days
            }
            return Series(
                name: Self.name(s, book), habitID: book.habitIDs(s).first, values: values, average: average)
        }
        let rangeWords = spec.rangeDays == nil ? "since \(Self.dayWords(range.start))" : "last \(range.days) days"
        label = [first.map { Self.name($0, book) }, rangeWords].compactMap { $0 }.joined(separator: ", ")
        if let first, case .amount(let total) = book.value(.rangeTotal, first, rangeDays: spec.rangeDays, at: .now) {
            figure = Self.amount(total, first, book, locale: locale)
        } else {
            figure = ""
        }
        if let first, !book.habitIDs(first).isEmpty,
            case .comparison(let c) = book.value(.comparison, first, rangeDays: spec.rangeDays, at: .now)
        {
            comparison = c
        } else {
            comparison = nil
        }
        summary = Self.summary(label: label, figure: figure, comparison: comparison, series: series, view: spec.view)
    }

    static func name(_ s: ChartSpec.Series, _ book: FigureBook) -> String {
        switch s.kind {
        case .habit: book.habits.first { $0.id == s.id }?.name ?? "Habit"
        case .category: (s.id ?? "other").capitalized
        case .mood: "Mood"
        case .weight: "Weight"
        }
    }

    static func amount(_ total: Double, _ s: ChartSpec.Series, _ book: FigureBook, locale: Locale) -> String {
        let habits = book.habits.filter { book.habitIDs(s).contains($0.id) }
        switch s.measure {
        case .spend:
            let currency = habits.compactMap(\.currency).first
            guard let currency else { return String(format: "%.2f", total) }
            return total.formatted(.currency(code: currency).locale(locale))
        case .count, .units:
            let unit = habits.count == 1 ? habits[0].unitLabel : nil
            return [Comparison.number(total), unit].compactMap { $0 }.joined(separator: " ")
        }
    }

    static func dayWords(_ day: DayKey) -> String {
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        return "\(day.day) \(months[day.month - 1]) \(day.year)"
    }

    static func summary(
        label: String, figure: String, comparison: Comparison?, series: [Series], view: ChartSpec.View
    ) -> String {
        var parts = ["\(label): \(figure)."]
        if let comparison { parts.append(comparison.line) }
        if let s = series.first, let peak = s.values.indices.max(by: { s.values[$0] < s.values[$1] }),
            s.values[peak] > 0
        {
            switch view {
            case .hours: parts.append("Most around \(String(format: "%02d", peak)):00.")
            case .weekdays:
                let names = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
                parts.append("Most on \(names[peak])s.")
            case .line: break
            }
        }
        return parts.joined(separator: " ")
    }
}
