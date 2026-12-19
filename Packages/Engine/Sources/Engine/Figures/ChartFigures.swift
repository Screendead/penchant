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
        /// The trailing average a line view draws over its buckets; empty for the other views and for mood and weight.
        public let average: [Double]
        /// For mood and weight, which bucket has a value (`values` holds 0 where none has); empty means every one.
        public let known: [Bool]
        /// True for the first series drawn again over the span before (`ChartSpec.comparePrevious`).
        public let previous: Bool
        /// The first day of each bucket, set for the previous span's series, whose days differ from `starts`.
        public let starts: [DayKey]

        init(
            name: String, habitID: String?, values: [Double], average: [Double], known: [Bool] = [],
            previous: Bool = false, starts: [DayKey] = []
        ) {
            self.name = name
            self.habitID = habitID
            self.values = values
            self.average = average
            self.known = known
            self.previous = previous
            self.starts = starts
        }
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
    /// The previous span's total in the first series' measure; nil unless the spec compares the span before.
    public let previousFigure: String?

    /// True when nothing in any series was logged in the range.
    public var empty: Bool {
        series.allSatisfy { s in
            s.known.isEmpty ? s.values.allSatisfy { $0 == 0 } : !s.known.contains(true)
        }
    }

    /// What a stored reply keeps, to tell later that its figures have changed.
    public func snapshot(at date: Date) -> ChartSpec.Snapshot {
        ChartSpec.Snapshot(
            figure: figure, values: series.first?.values ?? [], at: Int64((date.timeIntervalSince1970 * 1000).rounded()))
    }

    /// True when the live figures differ from the snapshot the reply was stored with ("Updated since this reply").
    public func changed(since snapshot: ChartSpec.Snapshot) -> Bool {
        snapshot.figure != figure || snapshot.values != (series.first?.values ?? [])
    }

    public init(_ spec: ChartSpec, book: FigureBook, locale: Locale = Locale(identifier: "en_GB")) {
        let drawn = spec.series + (spec.compare.map { [$0] } ?? [])
        let rangeDays = spec.rangeDays(today: book.today)
        let range = book.range(rangeDays, drawn)
        let first = spec.series.first
        view = spec.view
        stepDays = range.stepDays
        starts = (0..<range.bucketCount).map(range.bucketStart)
        var series = drawn.map { s in
            Self.series(s, range, spec.view, book, name: Self.name(s, book))
        }
        var previousFigure: String?
        if spec.comparePrevious, let first, let before = spec.previousRange(today: book.today) {
            let previous = UsageRange(
                today: before.start.adding(days: before.days - 1), rangeDays: before.days,
                stepDays: before.days > FigureBook.dailyStepMaxDays ? 7 : 1)
            let s = Self.series(
                first, previous, spec.view, book, name: Self.previousWords(spec, days: before.days), previous: true)
            series.append(s)
            if !book.habitIDs(first).isEmpty {
                let total = first.measure == .spend
                    ? book.spend(previous, first)
                    : Figures.usageStats(previous, book.figures.bucketTotals(previous, book.uses(first))).total
                previousFigure = Self.amount(total, first, book, locale: locale)
            }
        }
        self.series = series
        self.previousFigure = previousFigure
        let rangeWords =
            spec.span.map { "this \($0.rawValue)" }
            ?? (rangeDays == nil ? "since \(Self.dayWords(range.start))" : "last \(range.days) days")
        label = [first.map { Self.name($0, book) }, rangeWords].compactMap { $0 }.joined(separator: ", ")
        let figureID: FigureID = first?.measure == .spend ? .spend : .rangeTotal
        if let first, !book.habitIDs(first).isEmpty,
            case .amount(let total) = book.value(figureID, first, rangeDays: rangeDays, at: .now)
        {
            figure = Self.amount(total, first, book, locale: locale)
        } else {
            figure = ""
        }
        if let first, !book.habitIDs(first).isEmpty,
            case .comparison(let c) = book.value(.comparison, first, rangeDays: rangeDays, at: .now)
        {
            comparison = c
        } else {
            comparison = nil
        }
        summary = Self.summary(label: label, figure: figure, comparison: comparison, series: series, view: spec.view)
    }

    static func series(
        _ s: ChartSpec.Series, _ range: UsageRange, _ view: ChartSpec.View, _ book: FigureBook, name: String,
        previous: Bool = false
    ) -> Series {
        let starts = previous ? (0..<range.bucketCount).map(range.bucketStart) : []
        if s.kind == .mood || s.kind == .weight {
            let levels = book.levels(s)
            let means: [Double?]
            switch view {
            case .line: means = book.levelMeans(range, levels)
            case .weekdays: means = book.levelWeekdays(range, levels)
            case .hours: means = [Double?](repeating: nil, count: 24)
            }
            return Series(
                name: name, habitID: nil, values: means.map { $0 ?? 0 }, average: [], known: means.map { $0 != nil },
                previous: previous, starts: starts)
        }
        let uses = book.uses(s)
        let values: [Double]
        var average: [Double] = []
        switch view {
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
            name: name, habitID: book.habitIDs(s).first, values: values, average: average, previous: previous,
            starts: starts)
    }

    static func previousWords(_ spec: ChartSpec, days: Int) -> String {
        if let span = spec.span { return "Last \(span.rawValue)" }
        return "\(days) days before"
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
        case .units where habits.count == 1 && habits[0].strength != nil:
            let word: String
            switch habits[0].strength!.unit {
            case .ukUnit: word = total == 1 ? "unit" : "units"
            case .standardDrink: word = total == 1 ? "standard drink" : "standard drinks"
            case .grams: word = "g"
            case .mg: word = "mg"
            }
            return "\(Comparison.number(total)) \(word)"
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
