import Foundation
import Store

/// What Trends is showing: one habit or group, a range, a bucket, a measure, a view and what it is compared with.
/// Kept per device across launches; a coach chart's tap and Share hand one over whole.
public struct TrendsSelection: Codable, Hashable, Sendable {
    public enum Range: String, Codable, CaseIterable, Sendable {
        case days7, days30, days90, year, all

        /// Days back from today; nil is the whole journal.
        public var days: Int? {
            switch self {
            case .days7: 7
            case .days30: 30
            case .days90: 90
            case .year: 365
            case .all: nil
            }
        }

        public init(days: Int?) {
            switch days {
            case nil: self = .all
            case let n? where n <= 7: self = .days7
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
    /// The moving average's window in buckets; nil is `UsageRange.automaticWindow`, 1 draws none.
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
    /// The same as a number, in the selection's measure.
    public let usualPerDay: Double?
    /// One line on what a unit is, on the Units view only.
    public let unitNote: String?
    /// Habits a units group leaves out for having no strength: "Cider has no strength, so it's not in this total".
    public let leftOut: [String]
    /// The spoken summary of the chart.
    public let summary: String

    public init(
        figure: String, basis: String, usual: String?, usualPerDay: Double? = nil, unitNote: String?, leftOut: [String], summary: String
    ) {
        self.figure = figure
        self.basis = basis
        self.usual = usual
        self.usualPerDay = usualPerDay
        self.unitNote = unitNote
        self.leftOut = leftOut
        self.summary = summary
    }

    /// From the book's figure functions only; `book.days` must count evenings (`DayCounting.evening`). The figure,
    /// the usual and the readout read the chart's own buckets, so a 30-day weekly chart (28 days) and its figure agree.
    /// `chart`: the selection's own, when it is already made.
    public static func make(
        _ selection: TrendsSelection, book: FigureBook, chart made: ChartFigures? = nil, locale: Locale = Locale(identifier: "en_GB")
    ) -> TrendsFigures {
        let spec = selection.spec
        let chart = made ?? ChartFigures(spec, book: book, locale: locale, window: selection.window)
        let subject = selection.subject
        let members = book.habits.filter { book.habitIDs(subject).contains($0.id) }
        let words = ChartFigures.words(subject, book)
        let leftOut = leftOut(subject, members, book: book, chart: chart)
        // A group in unlike measures gets no sum.
        guard !members.isEmpty, subject.kind == .habit || words != nil, let first = chart.starts.first else {
            return TrendsFigures(
                figure: "", basis: "", usual: nil, unitNote: nil, leftOut: leftOut, summary: chart.summary)
        }
        let days = spec.rangeDays(today: book.today) == nil
            ? min(chart.starts.count * chart.stepDays, book.wholeDays([subject])) : chart.starts.count * chart.stepDays
        let perDay = (chart.series.first?.values.reduce(0, +) ?? 0) / Double(days)
        let figure: String
        let basis: String
        if let words, words.currency {
            figure = perDay.formatted(.currency(code: words.one).locale(locale))
            basis = "a day"
        } else {
            figure = Comparison.number(perDay)
            basis = words.map { (figure == "1" ? $0.one : $0.other) + " a day" } ?? "a day"
        }
        let usual = book.merged(subject).plainComparison(FigureBook.mergedID, span: first...book.today).usualPerDay
        return TrendsFigures(
            figure: figure, basis: basis,
            usual: usual.map { "Usually \(words?.currency == true ? $0.formatted(.currency(code: words!.one).locale(locale)) : Comparison.number($0))." },
            usualPerDay: usual, unitNote: subject.measure == .units ? unitNote(members) : nil, leftOut: leftOut,
            summary: chart.summary)
    }

    /// What one unit is, from the habits' shared strength; nil when they have none or differ.
    static func unitNote(_ habits: [FigureHabit]) -> String? {
        let strengths = habits.compactMap(\.strength)
        guard let unit = strengths.first?.unit, strengths.allSatisfy({ $0.unit == unit }) else { return nil }
        switch unit {
        case .ukUnit:
            return "A unit is \(Comparison.number(FigureStrength.gramsPerUkUnit)) g of alcohol."
        case .standardDrink:
            let grams = Set(strengths.compactMap(\.drinkGrams))
            return grams.count == 1 ? "A standard drink is \(Comparison.number(grams.first!)) g of alcohol." : nil
        case .grams: return "Grams of alcohol."
        case .mg: return "Milligrams of caffeine."
        }
    }

    /// A group's habits that cannot join its units or spend: those still in use, or logged in the chart's range.
    static func leftOut(_ subject: ChartSpec.Series, _ members: [FigureHabit], book: FigureBook, chart: ChartFigures)
        -> [String]
    {
        guard subject.kind == .category, subject.measure != .count, let first = chart.starts.first else { return [] }
        let logged = Set(book.days.uses.filter { book.days.dayModel.day(of: $0, counting: book.days.counting) >= first }
            .map(\.habitID))
        return members.filter { !$0.info.archived || logged.contains($0.id) }.compactMap { habit in
            switch subject.measure {
            case .units where habit.strength == nil: "\(habit.name) has no strength, so it's not in this total"
            case .spend where habit.costPerUnit == nil: "\(habit.name) has no price, so it's not in this total"
            default: nil
            }
        }
    }

    /// The groups Trends may offer: each category of two or more habits, in each measure its habits share. Units
    /// needs one strength unit among those that have one; spend one currency; a count one unit label or base unit.
    public static func groups(_ book: FigureBook) -> [ChartSpec.Series] {
        var order: [String] = []
        for habit in book.habits where !habit.info.archived && !order.contains(habit.category) {
            order.append(habit.category)
        }
        return order.flatMap { category -> [ChartSpec.Series] in
            let members = book.habits.filter { $0.category == category && !$0.info.archived }
            guard members.count > 1 else { return [] }
            var out: [ChartSpec.Series] = []
            if ChartFigures.words(members, .count) != nil { out.append(.init(.category, id: category)) }
            if Set(members.compactMap(\.strength?.unit)).count == 1 {
                out.append(.init(.category, id: category, measure: .units))
            }
            let priced = members.filter { $0.costPerUnit != nil }
            if !priced.isEmpty, Set(priced.compactMap(\.currency)).count == 1 {
                out.append(.init(.category, id: category, measure: .spend))
            }
            return out
        }
    }

    /// What the drag readout says for one bucket: "This week" for the week holding today, never "avg".
    public static func readout(
        _ selection: TrendsSelection, bucket index: Int, book: FigureBook, chart made: ChartFigures? = nil,
        locale: Locale = Locale(identifier: "en_GB")
    ) -> BucketReadout? {
        var spec = selection.spec
        spec.view = .line
        let chart = made?.view == .line ? made! : ChartFigures(spec, book: book, locale: locale, window: selection.window)
        guard chart.starts.indices.contains(index), let values = chart.series.first?.values,
              values.indices.contains(index)
        else { return nil }
        let start = chart.starts[index]
        let words = ChartFigures.words(selection.subject, book)
        let amount = ChartFigures.amount(values[index], words, locale: locale)
        guard chart.stepDays == 1 else {
            return BucketReadout(when: when(start, stepDays: chart.stepDays, today: book.today), amount: amount, day: nil, late: nil)
        }
        let late = book.figures.afterMidnight(on: start, book.uses(selection.subject))
        let lateWords = words?.currency == true
            ? late.formatted(.currency(code: words!.one).locale(locale)) : Comparison.number(late)
        return BucketReadout(
            when: when(start, stepDays: 1, today: book.today),
            amount: amount, day: start,
            late: late > 0 ? "\(lateWords) after midnight counted to this evening" : nil)
    }

    /// "Today", "Tue 8 Dec", "This week", "Week of 1 Dec".
    public static func when(_ start: DayKey, stepDays: Int, today: DayKey) -> String {
        guard stepDays > 1 else { return start == today ? "Today" : weekday(start) + " " + dayWords(start, today: today) }
        return start <= today && today <= start.adding(days: stepDays - 1) ? "This week" : "Week of \(dayWords(start, today: today))"
    }

    static func weekday(_ day: DayKey) -> String {
        ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"][day.weekdayIndex]
    }

    /// "8 Dec", with the year when it is not this year's.
    static func dayWords(_ day: DayKey, today: DayKey) -> String {
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        return "\(day.day) \(months[day.month - 1])" + (day.year == today.year ? "" : " \(day.year)")
    }
}

/// One bucket under the finger.
public struct BucketReadout: Hashable, Sendable {
    /// "Tue 8 Dec", "Today", "This week", "Week of 1 Dec".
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

    /// Rows past this many merge into "Other".
    public static let maxAreas = 6

    /// Each of the chart's buckets' tagged entries by area, in entries whatever the measure.
    public static func shares(_ selection: TrendsSelection, book: FigureBook) -> TriggerShares {
        var subject = selection.subject
        subject.measure = .count
        let spec = selection.spec
        let range = book.range(
            spec.rangeDays(today: book.today), spec.series + (spec.compare.map { [$0] } ?? []), bucket: spec.bucket)
        return book.figures.triggerShares(range, book.uses(subject), maxAreas: maxAreas)
    }

    /// Over the chart's range, in entries whatever the measure: an entry tagged in two areas counts once in each, and
    /// once in `tagged`. Most tagged first; "Other", if any, last.
    public static func make(_ selection: TrendsSelection, book: FigureBook) -> TriggerBreakdown {
        var subject = selection.subject
        subject.measure = .count
        let spec = selection.spec
        let range = book.range(
            spec.rangeDays(today: book.today), spec.series + (spec.compare.map { [$0] } ?? []), bucket: spec.bucket)
        var counts: [(String, Int)] = []
        var tagged: [[String]] = []
        for use in book.uses(subject) where range.bucket(of: book.days.dayModel.day(of: use, counting: book.days.counting)) != nil {
            let areas = TriggerShares.areas(of: use.triggers)
            guard !areas.isEmpty else { continue }
            tagged.append(areas)
            for area in areas {
                if let i = counts.firstIndex(where: { $0.0 == area }) { counts[i].1 += 1 } else { counts.append((area, 1)) }
            }
        }
        let ranked = counts.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : utf16Less($0.0, $1.0) }
        guard ranked.count > maxAreas else {
            return TriggerBreakdown(
                areas: ranked.map { Area(label: TriggerShares.areaLabel($0.0), entries: $0.1) }, tagged: tagged.count)
        }
        let kept = ranked.prefix(maxAreas - 1)
        let keptAreas = Set(kept.map(\.0))
        let other = tagged.filter { $0.contains { !keptAreas.contains($0) } }.count
        return TriggerBreakdown(
            areas: kept.map { Area(label: TriggerShares.areaLabel($0.0), entries: $0.1) }
                + [Area(label: TriggerShares.areaLabel(TriggerShares.otherArea), entries: other)],
            tagged: tagged.count)
    }
}
