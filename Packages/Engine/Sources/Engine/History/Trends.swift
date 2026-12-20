import Foundation
import Store

/// What Trends is showing: one habit or group, a range, a bucket, a measure, a view and what it is compared with.
/// Kept per device across launches; a coach chart's tap and Share hand one over whole.
public struct TrendsSelection: Codable, Hashable, Sendable {
    public enum Range: String, Codable, CaseIterable, Sendable {
        case days30, days90, year, all

        /// Days back from today; nil is the whole journal.
        public var days: Int? {
            switch self {
            case .days30: 30
            case .days90: 90
            case .year: 365
            case .all: nil
            }
        }

        public init(days: Int?) {
            switch days {
            case nil: self = .all
            case let n? where n <= 30: self = .days30
            case let n? where n <= 90: self = .days90
            default: self = .year
            }
        }
    }

    /// Compared series past this many are dropped.
    public static let maxCompared = 3

    /// The habit or group drawn. A group totals only in a shared measure (`TrendsFigures.leftOut`).
    public var subject: ChartSpec.Series
    public var range: Range
    /// Nil: a day up to 90 days, a week past it.
    public var bucket: ChartSpec.Bucket?
    public var view: ChartSpec.View
    /// Other habits, as thin lines. Never drawn on Spend or Units.
    public var compared: [String]
    public var mood: Bool
    public var weight: Bool
    /// One Health measure, dashed under the line; its id is the Health seam's.
    public var health: String?
    /// The moving average's window in buckets; nil is `UsageRange.defaultWindow`.
    public var window: Int?

    public init(
        subject: ChartSpec.Series, range: Range = .days30, bucket: ChartSpec.Bucket? = nil, view: ChartSpec.View = .line,
        compared: [String] = [], mood: Bool = false, weight: Bool = false, health: String? = nil, window: Int? = nil
    ) {
        self.subject = subject
        self.range = range
        self.bucket = bucket
        self.view = view
        self.compared = compared
        self.mood = mood
        self.weight = weight
        self.health = health
        self.window = window
    }

    public init(habit id: String) { self.init(subject: ChartSpec.Series(.habit, id: id)) }

    /// A coach chart's spec as Trends opens it: its first series, range, bucket and view.
    public init?(_ spec: ChartSpec, today: DayKey) {
        guard let first = spec.series.first, first.kind == .habit || first.kind == .category else { return nil }
        let others = spec.series.dropFirst() + (spec.compare.map { [$0] } ?? [])
        self.init(
            subject: first, range: Range(days: spec.rangeDays(today: today)), bucket: spec.bucket, view: spec.view,
            compared: others.filter { $0.kind == .habit }.compactMap(\.id).prefix(Self.maxCompared).map { $0 },
            mood: others.contains { $0.kind == .mood }, weight: others.contains { $0.kind == .weight })
    }

    /// What the one chart component draws for this selection. Compared habits follow the subject in `series`;
    /// mood or weight rides in `compare` on its own axis, mood first when both are on.
    public var spec: ChartSpec {
        let counts = subject.measure == .count
        let lines = counts ? compared.prefix(Self.maxCompared).map { ChartSpec.Series(.habit, id: $0) } : []
        let level: ChartSpec.Series? = !counts ? nil : mood ? .init(.mood) : weight ? .init(.weight) : nil
        return ChartSpec(
            series: [subject] + lines, rangeDays: range.days, view: view, compare: level, line: true, span: nil,
            bucket: bucket)
    }
}

/// Everything Trends' page says beside its chart. Views draw this and compute nothing.
public struct TrendsFigures: Hashable, Sendable {
    /// The large figure and its basis, named once: "1.8", "glasses a day".
    public let figure: String
    public let basis: String
    /// "Usually 1.4."; nil where there is no usual yet.
    public let usual: String?
    /// One description, shown under "description, not a finding"; nil when the journal gives none.
    public let description: String?
    /// One line on what a unit is, on the Units view only.
    public let unitNote: String?
    /// Habits a units group leaves out for having no strength: "Cider has no strength, so it's not in this total".
    public let leftOut: [String]
    /// The spoken summary of the chart.
    public let summary: String

    public init(
        figure: String, basis: String, usual: String?, description: String?, unitNote: String?, leftOut: [String],
        summary: String
    ) {
        self.figure = figure
        self.basis = basis
        self.usual = usual
        self.description = description
        self.unitNote = unitNote
        self.leftOut = leftOut
        self.summary = summary
    }

    /// From the book's figure functions only; `book.days` must count evenings (`DayCounting.evening`).
    public static func make(_ selection: TrendsSelection, book: FigureBook, locale: Locale = Locale(identifier: "en_GB")) -> TrendsFigures {
        let chart = ChartFigures(selection.spec, book: book, locale: locale)
        var perDay = 0.0
        if case .amount(let x) = book.value(.dailyAverage, selection.subject, rangeDays: selection.range.days, at: .now) {
            perDay = x
        }
        let habit = selection.subject.kind == .habit ? book.habits.first { $0.id == selection.subject.id } : nil
        let unit = selection.subject.measure == .count ? habit?.unitLabel : nil
        return TrendsFigures(
            figure: Comparison.number(perDay), basis: (unit.map { $0 + " " } ?? "") + "a day",
            usual: chart.comparison?.usualPerDay.map { "Usually \(Comparison.number($0))." }, description: nil,
            unitNote: nil, leftOut: [], summary: chart.summary)
    }

    /// What the drag readout says for one bucket: "this week" for the bucket holding today, never "avg".
    public static func readout(
        _ selection: TrendsSelection, bucket index: Int, book: FigureBook, locale: Locale = Locale(identifier: "en_GB")
    ) -> BucketReadout? {
        nil
    }
}

/// One bucket under the finger.
public struct BucketReadout: Hashable, Sendable {
    /// "Tue 8 Dec", "this week", "Week of 1 Dec".
    public let when: String
    /// "4 glasses".
    public let amount: String
    /// A day bucket's day, which a tap opens; nil for a week.
    public let day: DayKey?
    /// "1 after midnight counted to this evening"; nil when none was.
    public let late: String?

    public init(when: String, amount: String, day: DayKey?, late: String?) {
        self.when = when
        self.amount = amount
        self.day = day
        self.late = late
    }
}

/// "What set it off": tagged entries by area over the range, counted in entries.
public struct TriggerBreakdown: Hashable, Sendable {
    public struct Area: Hashable, Sendable {
        public let label: String
        public let entries: Int

        public init(label: String, entries: Int) {
            self.label = label
            self.entries = entries
        }
    }

    public let areas: [Area]
    /// "of 23 tagged entries".
    public let tagged: Int

    public init(areas: [Area], tagged: Int) {
        self.areas = areas
        self.tagged = tagged
    }

    public static func make(_ selection: TrendsSelection, book: FigureBook) -> TriggerBreakdown {
        TriggerBreakdown(areas: [], tagged: 0)
    }
}
