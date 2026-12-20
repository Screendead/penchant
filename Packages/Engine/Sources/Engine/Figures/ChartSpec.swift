import Foundation
import Store

/// What a `chart` block or Trends draws (`coach-kit-and-actions.md` 5.2). A reply names a spec; the phone fills it
/// from the figure functions, so the model never writes a number.
///
/// It encodes in the wire's shape (`{series: [{habit: id, measure}], range: "30d" | "this month" | "all", view,
/// compare: {series} | "previous", line}`) and also reads the shape stored before it (`kind`/`id`, `rangeDays`).
public struct ChartSpec: Codable, Hashable, Sendable {
    public struct Series: Codable, Hashable, Sendable {
        public enum Kind: String, Codable, Sendable, CaseIterable { case habit, category, mood, weight }
        public enum Measure: String, Codable, Sendable { case count, units, spend }

        public var kind: Kind
        /// The habit's id or the category's name; nil for mood and weight.
        public var id: String?
        public var measure: Measure

        public init(_ kind: Kind, id: String? = nil, measure: Measure = .count) {
            self.kind = kind
            self.id = id
            self.measure = measure
        }

        private struct Key: CodingKey {
            var stringValue: String
            var intValue: Int? { nil }
            init(_ s: String) { stringValue = s }
            init?(stringValue: String) { self.stringValue = stringValue }
            init?(intValue: Int) { nil }
        }

        /// Throws on a kind this build does not draw (a nutrient series), so the block falls back to its alt.
        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Key.self)
            measure = try c.decodeIfPresent(Measure.self, forKey: Key("measure")) ?? .count
            if let old = try c.decodeIfPresent(Kind.self, forKey: Key("kind")) {
                kind = old
                id = try c.decodeIfPresent(String.self, forKey: Key("id"))
                return
            }
            guard let found = Kind.allCases.first(where: { c.contains(Key($0.rawValue)) }) else {
                throw DecodingError.dataCorrupted(.init(codingPath: c.codingPath, debugDescription: "series kind"))
            }
            kind = found
            id = (try? c.decodeIfPresent(String.self, forKey: Key(found.rawValue))) ?? nil
            if id == nil, found == .habit || found == .category {
                id = try c.decodeIfPresent(String.self, forKey: Key("id"))
            }
        }

        public func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: Key.self)
            if let id { try c.encode(id, forKey: Key(kind.rawValue)) } else { try c.encode(true, forKey: Key(kind.rawValue)) }
            try c.encode(measure, forKey: Key("measure"))
        }
    }

    public enum View: String, Codable, Sendable { case line, hours, weekdays }

    /// A line view's bucket. Weeks are whole weeks back from today, never Monday to Sunday.
    public enum Bucket: String, Codable, Sendable { case day, week }

    /// A range that starts at the calendar unit's first day and runs to today ("this month").
    public enum CalendarSpan: String, Codable, Sendable { case week, month, year }

    /// The figures a stored reply showed when it was made, so a later look can say "Updated since this reply".
    public struct Snapshot: Codable, Hashable, Sendable {
        public var figure: String
        public var values: [Double]
        /// Milliseconds since the epoch.
        public var at: Int64

        public init(figure: String, values: [Double], at: Int64) {
            self.figure = figure
            self.values = values
            self.at = at
        }
    }

    public var series: [Series]
    /// Days back from today; nil is the whole journal. Ignored while `span` is set.
    public var rangeDays: Int?
    public var view: View
    public var compare: Series?
    /// Draws the habit's own line where it has one.
    public var line: Bool
    public var span: CalendarSpan?
    /// Draws the first series again over the span before (the previous month for "this month").
    public var comparePrevious: Bool
    /// Phone-written; never on the wire from the server.
    public var snapshot: Snapshot?
    /// Nil: a day up to `FigureBook.dailyStepMaxDays`, then a week.
    public var bucket: Bucket?

    public init(series: [Series], rangeDays: Int? = 30, view: View = .line, compare: Series? = nil, line: Bool = false) {
        self.init(series: series, rangeDays: rangeDays, view: view, compare: compare, line: line, span: nil)
    }

    public init(
        series: [Series], rangeDays: Int? = 30, view: View = .line, compare: Series? = nil, line: Bool = false,
        span: CalendarSpan?, comparePrevious: Bool = false, snapshot: Snapshot? = nil, bucket: Bucket? = nil
    ) {
        self.bucket = bucket
        self.series = series
        self.rangeDays = rangeDays
        self.view = view
        self.compare = compare
        self.line = line
        self.span = span
        self.comparePrevious = comparePrevious
        self.snapshot = snapshot
    }

    /// The range in days ending today, with `span` counted from its first day; nil is the whole journal.
    public func rangeDays(today: DayKey) -> Int? {
        guard let span else { return rangeDays }
        return Self.spanStart(span, today: today).days(to: today) + 1
    }

    /// The span before the drawn one: the whole previous calendar unit, else as many days just before. Nil for the
    /// whole journal.
    public func previousRange(today: DayKey) -> (start: DayKey, days: Int)? {
        if let span {
            let before = Self.spanStart(span, today: today).adding(days: -1)
            let start = Self.spanStart(span, today: before)
            return (start, start.days(to: before) + 1)
        }
        guard let rangeDays else { return nil }
        let days = max(1, rangeDays)
        return (today.adding(days: -(2 * days - 1)), days)
    }

    static func spanStart(_ span: CalendarSpan, today: DayKey) -> DayKey {
        switch span {
        case .week: today.monday
        case .month: DayKey(year: today.year, month: today.month, day: 1)!
        case .year: DayKey(year: today.year, month: 1, day: 1)!
        }
    }

    // MARK: Codable

    private enum Keys: String, CodingKey {
        case series, range, rangeDays, view, compare, previous, line, snapshot, bucket
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        series = try c.decode([Series].self, forKey: .series)
        view = try c.decodeIfPresent(View.self, forKey: .view) ?? .line
        line = try c.decodeIfPresent(Bool.self, forKey: .line) ?? false
        snapshot = try c.decodeIfPresent(Snapshot.self, forKey: .snapshot)
        // An unknown bucket word draws the automatic one rather than losing the chart.
        bucket = (try? c.decodeIfPresent(Bucket.self, forKey: .bucket)) ?? nil
        span = nil
        if c.contains(.range) {
            if let days = try? c.decode(Int.self, forKey: .range) {
                rangeDays = days
            } else {
                let text = try c.decode(String.self, forKey: .range)
                guard let parsed = Self.parseRange(text) else {
                    throw DecodingError.dataCorruptedError(forKey: .range, in: c, debugDescription: "range \(text)")
                }
                (rangeDays, span) = parsed
            }
        } else if c.contains(.rangeDays) {
            rangeDays = try c.decodeIfPresent(Int.self, forKey: .rangeDays)
        } else {
            // The stored shape left rangeDays out for the whole journal; the wire's default is 30 days.
            rangeDays = Self.storedShape(try c.nestedUnkeyedContainer(forKey: .series)) ? nil : 30
        }
        if let text = try? c.decode(String.self, forKey: .compare) {
            guard text.lowercased().hasPrefix("previous") else {
                throw DecodingError.dataCorruptedError(forKey: .compare, in: c, debugDescription: "compare \(text)")
            }
            compare = nil
            comparePrevious = true
        } else {
            compare = try c.decodeIfPresent(Series.self, forKey: .compare)
            comparePrevious = try c.decodeIfPresent(Bool.self, forKey: .previous) ?? false
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(series, forKey: .series)
        try c.encode(rangeText, forKey: .range)
        try c.encode(view, forKey: .view)
        if let compare {
            try c.encode(compare, forKey: .compare)
            if comparePrevious { try c.encode(true, forKey: .previous) }
        } else if comparePrevious {
            try c.encode("previous", forKey: .compare)
        }
        if line { try c.encode(true, forKey: .line) }
        try c.encodeIfPresent(snapshot, forKey: .snapshot)
        try c.encodeIfPresent(bucket, forKey: .bucket)
    }

    /// The wire's `range`.
    public var rangeText: String {
        if let span { return "this \(span.rawValue)" }
        guard let rangeDays else { return "all" }
        return "\(rangeDays)d"
    }

    /// "all", "this week|month|year", a bare number of days, or a count with d, w, m (30 days) or y (365 days):
    /// "30d", "12w", "1y", "90 days".
    static func parseRange(_ text: String) -> (Int?, CalendarSpan?)? {
        let t = text.lowercased().trimmingCharacters(in: .whitespaces)
        if t == "all" { return (nil, nil) }
        if t.hasPrefix("this ") {
            guard let span = CalendarSpan(rawValue: String(t.dropFirst(5))) else { return nil }
            return (nil, span)
        }
        let digits = t.prefix { $0.isNumber }
        guard let n = Int(digits), n > 0, n <= 36_500 else { return nil }
        let per: Int
        switch t.dropFirst(digits.count).trimmingCharacters(in: .whitespaces) {
        case "", "d", "day", "days": per = 1
        case "w", "week", "weeks": per = 7
        case "m", "month", "months": per = 30
        case "y", "year", "years": per = 365
        default: return nil
        }
        return (n * per, nil)
    }

    private struct KindProbe: Decodable {
        let kind: String?
    }

    private static func storedShape(_ series: UnkeyedDecodingContainer) -> Bool {
        var series = series
        return ((try? series.decode(KindProbe.self))?.kind) != nil
    }
}

/// The figure functions a `stat` or `chart` block may name (`insights-and-models.md` 2a). Each is a pure function
/// of the day model and a range, proven against Dart-made goldens.
public enum FigureID: String, Codable, CaseIterable, Sendable {
    case rangeTotal, dailyAverage, peakDay, unitsTotal, spend, groupTotals, hourProfile, weekdayGrid, triggerShares
    case comparison, usualByNow
}
