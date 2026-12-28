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
        /// The buckets drawn paler; empty means none.
        public let pale: [Bool]
        /// True for the first series drawn again over the span before (`ChartSpec.comparePrevious`).
        public let previous: Bool
        /// The first day of each bucket, set for the previous span's series, whose days differ from `starts`.
        public let starts: [DayKey]

        init(
            name: String, habitID: String?, values: [Double], average: [Double], known: [Bool] = [], pale: [Bool] = [],
            previous: Bool = false, starts: [DayKey] = []
        ) {
            self.name = name
            self.habitID = habitID
            self.values = values
            self.average = average
            self.known = known
            self.pale = pale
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
    /// How many buckets the average spans; 1 draws none.
    public let window: Int
    public let series: [Series]
    public let summary: String
    /// The previous span's total in the first series' measure; nil unless the spec compares the span before.
    public let previousFigure: String?
    /// What `previousFigure` covers: "Last month", or "Same days last month" while the span is still running.
    public let previousLabel: String?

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

    /// A nutrient a day, for the same chart a habit draws in. A day with no figure has no bar.
    public init(_ trend: FoodTrend, name: String, unit: String) {
        view = .line
        label = "\(name), last \(trend.starts.count) days"
        figure = trend.average.map { "\(Comparison.number($0.rounded())) \(unit) a day" } ?? ""
        comparison = nil
        starts = trend.starts
        stepDays = 1
        window = 1
        series = [
            Series(
                name: name, habitID: nil, values: trend.values.map { $0 ?? 0 }, average: [], known: trend.values.map { $0 != nil }, pale: trend.part)
        ]
        previousFigure = nil
        previousLabel = nil
        summary = "\(label): \(figure)."
    }

    /// `window` picks the average's length; nil leaves it to `UsageRange.automaticWindow`.
    public init(_ spec: ChartSpec, book: FigureBook, locale: Locale = Locale(identifier: "en_GB"), window picked: Int? = nil) {
        let drawn = spec.series + (spec.compare.map { [$0] } ?? [])
        let rangeDays = spec.rangeDays(today: book.today)
        let range = book.range(rangeDays, drawn, bucket: spec.bucket)
        let first = spec.series.first
        view = spec.view
        stepDays = range.stepDays
        let window = picked.map { UsageRange.effectiveWindow($0, bucketCount: range.bucketCount) }
            ?? UsageRange.automaticWindow(stepDays: range.stepDays, bucketCount: range.bucketCount)
        self.window = window
        starts = (0..<range.bucketCount).map(range.bucketStart)
        var series = drawn.map { s in
            Self.series(s, range, spec.view, book, name: Self.name(s, book), window: window)
        }
        let rangeWords =
            spec.span.map { "this \($0.rawValue)" }
            ?? (rangeDays == nil ? "since \(Self.dayWords(book.today.adding(days: 1 - book.averagedDays(nil, drawn, range))))" : "last \(range.days) days")
        // Several counted series speak as one total when they share a unit, and as none when they do not.
        let counted = book.distinct(drawn.filter { $0.kind != .mood && $0.kind != .weight && !book.habitIDs($0).isEmpty })
        let unitWords = Set(counted.map(\.measure)).count == 1
            ? Self.words(counted.flatMap { s in book.habits.filter { book.habitIDs(s).contains($0.id) } }, counted[0].measure)
            : nil
        let headline: [ChartSpec.Series]
        let name: String?
        if counted.count > 1 {
            if unitWords != nil {
                headline = counted
                let categories = Set(counted.flatMap { s in book.habits.filter { book.habitIDs(s).contains($0.id) } }.map(\.category))
                if categories.count == 1, categories.first != "other" {
                    name = categories.first!.capitalized
                } else {
                    let names = counted.map { Self.name($0, book) }
                    name = names.dropLast().joined(separator: ", ") + " and " + names.last!
                }
            } else {
                headline = []
                name = nil
            }
        } else {
            headline = first.map { book.habitIDs($0).isEmpty ? [] : [$0] } ?? []
            name = first.map { Self.name($0, book) }
        }
        let words = counted.count > 1 ? unitWords : first.map { Self.words($0, book) } ?? nil
        var previousFigure: String?
        var previousWords: String?
        if spec.comparePrevious, let first, let before = spec.previousRange(today: book.today) {
            // A span still running is set against the same days of the span before, never its whole.
            let sameDays = spec.span == nil ? before.days : min(before.days, range.days)
            let previous = UsageRange(
                today: before.start.adding(days: sameDays - 1), rangeDays: sameDays,
                stepDays: before.days > FigureBook.dailyStepMaxDays ? 7 : 1)
            let partName = Self.previousWords(spec, days: before.days)
            previousWords = sameDays < before.days ? "Same days \(partName.lowercased())" : partName
            let parts = (headline.isEmpty ? [first] : headline).map {
                Self.series($0, previous, spec.view, book, name: partName, window: window, previous: true)
            }
            series.append(
                parts.count == 1
                    ? parts[0]
                    : Series(
                        name: parts[0].name, habitID: parts[0].habitID,
                        values: parts.dropFirst().reduce(parts[0].values) { zip($0, $1.values).map(+) },
                        average: parts.dropFirst().reduce(parts[0].average) { zip($0, $1.average).map(+) }, previous: true,
                        starts: parts[0].starts))
            if !headline.isEmpty {
                let total = headline.reduce(0.0) { sum, s in
                    sum + (s.measure == .spend
                        ? book.spend(previous, s)
                        : Figures.usageStats(previous, book.figures.bucketTotals(previous, book.uses(s))).total)
                }
                previousFigure = Self.amount(total, words, locale: locale)
            }
        }
        self.series = series
        self.previousFigure = previousFigure
        self.previousLabel = previousFigure == nil ? nil : previousWords
        let labelWords = [name, rangeWords].compactMap { $0 }.joined(separator: ", ")
        label = labelWords.prefix(1).uppercased() + labelWords.dropFirst()
        func total(_ s: ChartSpec.Series) -> Double {
            guard case .amount(let t) = book.value(s.measure == .spend ? .spend : .rangeTotal, s, rangeDays: rangeDays, at: .now)
            else { return 0 }
            return t
        }
        if !headline.isEmpty {
            figure = Self.amount(headline.map(total).reduce(0, +), words, locale: locale)
            comparison = headline.count == 1
                ? {
                    if case .comparison(let c) = book.value(.comparison, headline[0], rangeDays: rangeDays, at: .now) { return c }
                    return nil
                }()
                : book.comparison(headline, rangeDays: rangeDays)
        } else {
            figure = ""
            comparison = nil
        }
        // Counted in different words they have no figure between them, so each is spoken with its own.
        let each = !headline.isEmpty || counted.count < 2 ? nil : counted.map {
            "\(Self.name($0, book)) \(Self.amount(total($0), Self.words($0, book), locale: locale))"
        }.joined(separator: ", ")
        summary = Self.summary(label: label, figure: each ?? figure, comparison: comparison, series: series, view: spec.view)
    }

    static func series(
        _ s: ChartSpec.Series, _ range: UsageRange, _ view: ChartSpec.View, _ book: FigureBook, name: String,
        window: Int, previous: Bool = false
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
            if window > 1 { average = Figures.movingAverage(values, window: window) }
        case .hours:
            values = book.figures.hourProfile(range, uses, capped: false).hours
        case .weekdays:
            values = book.figures.weekdayHours(range, uses, capped: false).days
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

    /// The words a series' total is counted in, for one and for more; for spend the currency code as both. Nil where
    /// its habits count in different words.
    static func words(_ s: ChartSpec.Series, _ book: FigureBook) -> Words? {
        words(book.habits.filter { book.habitIDs(s).contains($0.id) }, s.measure)
    }

    /// The words habits counted together are counted in: their shared label, else their shared base unit ("drinks").
    static func words(_ habits: [FigureHabit], _ measure: ChartSpec.Series.Measure) -> Words? {
        switch measure {
        case .spend:
            let codes = Set(habits.compactMap(\.currency))
            return codes.count == 1 ? Words(one: codes.first!, other: codes.first!, currency: true) : nil
        case .units where habits.contains(where: { $0.strength != nil }):
            // A habit with no strength is left out of a units group (`FigureBook.uses`).
            let units = Set(habits.compactMap { $0.strength?.unit })
            guard units.count == 1 else { return nil }
            switch units.first! {
            case .ukUnit: return Words(one: "unit", other: "units")
            case .standardDrink: return Words(one: "standard drink", other: "standard drinks")
            case .grams: return Words(one: "g", other: "g")
            case .mg: return Words(one: "mg", other: "mg")
            }
        case .count, .units:
            let all = Set(habits.map { Words(one: $0.unitSingular, other: $0.unitLabel) })
            if all.count == 1 { return all.first! }
            let bases = Set(habits.map(\.baseUnit))
            guard bases.count == 1, let base = bases.first!, !base.isEmpty else { return nil }
            return Words(one: base, other: base + "s")
        }
    }

    struct Words: Hashable {
        let one: String
        let other: String
        var currency = false
    }

    static func amount(_ total: Double, _ words: Words?, locale: Locale = Locale(identifier: "en_GB")) -> String {
        guard let words else { return Comparison.number(total) }
        if words.currency { return total.formatted(.currency(code: words.one).locale(locale)) }
        let number = Comparison.number(total)
        return "\(number) \(number == "1" ? words.one : words.other)"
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
