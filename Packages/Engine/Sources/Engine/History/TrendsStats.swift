import Foundation
import Store

/// The figures over Trends' chart: the range's total, its average and its peak, or how often it went over the habit's
/// own line; then what was spent and what it came to in units, over the last 7 days and over the range. The frozen
/// app's `usageStats`, `lastSevenDaysTotal` and `bucketUnits`, read off the chart's own buckets.
public struct TrendsStats: Hashable, Sendable {
    public struct Tile: Hashable, Sendable {
        public let label: String
        public let value: String
        /// The word after the value: "glasses".
        public let unit: String?
        public let detail: String?

        public init(label: String, value: String, unit: String?, detail: String?) {
            self.label = label
            self.value = value
            self.unit = unit
            self.detail = detail
        }
    }

    /// The habit's count, else a group's chosen measure, in the chart's buckets.
    public let totals: [Double]
    public let total: Tile
    public let average: Tile
    public let peak: Tile
    /// Last 7 days, then the range where it is longer; empty without a price.
    public let spend: [Tile]
    /// The same in the habit's strength; empty without one.
    public let units: [Tile]
    /// Entries in the range with no strength to count.
    public let withoutStrength: Int
    let stepDays: Int
    let locale: Locale

    /// The buckets strictly over a line of the buckets' own period; nil for a line kept over another.
    public func over(_ line: HabitLine) -> Tile? {
        guard matches(line) else { return nil }
        let n = totals.count { $0 > line.amount }
        let one = stepDays == 1 ? "day" : "week"
        return Tile(
            label: "Over your line", value: String(n), unit: n == 1 ? one : one + "s",
            detail: "line \(Self.count(line.amount, locale)) a \(line.period == .day ? "day" : "week")")
    }

    public func matches(_ line: HabitLine) -> Bool { (line.period == .day) == (stepDays == 1) }

    public static func make(_ selection: TrendsSelection, book: FigureBook, locale: Locale = Locale(identifier: "en_GB")) -> TrendsStats? {
        let spec = selection.spec
        let drawn = spec.series + (spec.compare.map { [$0] } ?? [])
        let rangeDays = spec.rangeDays(today: book.today)
        let range = book.range(rangeDays, drawn, bucket: spec.bucket)
        var subject = selection.subject
        let habit = subject.kind == .habit ? book.habits.first { $0.id == subject.id } : nil
        if habit != nil { subject.measure = .count }
        guard !book.habitIDs(subject).isEmpty else { return nil }
        let words = ChartFigures.words(subject, book)
        let totals = book.figures.bucketTotals(range, book.uses(subject))
        let stats = Figures.usageStats(range, totals)
        // The whole journal's first week can begin before the journal does.
        let days = rangeDays == nil ? book.averagedDays(nil, [subject], range) : range.days
        let average = rangeDays == nil ? stats.total / Double(days) * Double(range.stepDays) : stats.average
        let money = words?.currency == true ? words?.one : nil
        func shown(_ x: Double) -> String { money.map { Self.money(x, $0, locale) } ?? count(x, locale) }
        let span = rangeDays == nil ? "all time" : "last \(count(Double(range.days), locale)) days"
        let peakDay = range.bucketStart(stats.peakIndex)
        let peakWords = range.stepDays == 1
            ? peakDay == book.today ? "Today" : TrendsFigures.weekday(peakDay) + " " + TrendsFigures.dayWords(peakDay, today: book.today)
            : "week of " + TrendsFigures.dayWords(peakDay, today: book.today)

        /// The last 7 days' tile and the range's, from a measure's bucket totals.
        func pair(_ totals: [Double], week: String, all: String, detail: String?, show: (Double) -> (String, String?), asked: Bool) -> [Tile] {
            var tiles: [Tile] = []
            if let seven = lastSevenDays(range, totals) {
                let (value, unit) = show(seven)
                tiles.append(Tile(label: week, value: value, unit: unit, detail: detail))
            }
            // A group charted in this measure has it as its total.
            if range.days > 7, !asked {
                let (value, unit) = show(totals.reduce(0, +))
                tiles.append(Tile(label: all, value: value, unit: unit, detail: span))
            }
            return tiles
        }
        let asked = selection.subject.kind == .category ? selection.subject.measure : nil

        var spend: [Tile] = []
        let priced = ChartSpec.Series(subject.kind, id: subject.id, measure: .spend)
        if let code = ChartFigures.words(priced, book)?.one {
            let totals = book.figures.bucketTotals(range, book.uses(priced))
            let each = habit.flatMap { h in h.costPerUnit.map { "\(Self.money($0, code, locale)) per \(h.unitSingular)" } }
            spend = pair(
                totals, week: "Spent, last 7 days", all: "Spent in all", detail: each, show: { (Self.money($0, code, locale), nil) },
                asked: asked == .spend)
        }

        var units: [Tile] = []
        var without = 0
        let strengths = book.habits.filter { book.habitIDs(subject).contains($0.id) }.compactMap(\.strength)
        if let strength = strengths.first, strengths.allSatisfy({ $0.unit == strength.unit }) {
            let uses = book.uses(ChartSpec.Series(subject.kind, id: subject.id, measure: .units))
            let noun = strength.noun
            units = pair(
                book.figures.bucketTotals(range, uses), week: "\(noun), last 7 days", all: "\(noun) in all",
                detail: habit == nil ? nil : strength.serving(locale), show: { (strength.number($0, locale), strength.word($0)) },
                asked: asked == .units)
            if habit != nil {
                without = book.uses(subject).count {
                    strength.of($0) == nil && range.bucket(of: book.days.dayModel.day(of: $0, counting: book.days.counting)) != nil
                }
            }
        }
        return TrendsStats(
            totals: totals,
            total: Tile(label: "Total", value: shown(stats.total), unit: money == nil ? words.map { stats.total == 1 ? $0.one : $0.other } : nil, detail: span),
            average: Tile(
                label: "Average",
                value: money == nil
                    ? average.formatted(.number.precision(.fractionLength(1)).rounded(rule: .toNearestOrAwayFromZero).locale(locale)) : shown(average),
                unit: nil, detail: range.stepDays == 1 ? "a day" : "a week"),
            peak: Tile(label: "Peak", value: shown(totals[stats.peakIndex]), unit: nil, detail: stats.total == 0 ? "none yet" : peakWords),
            spend: spend, units: units, withoutStrength: without, stepDays: range.stepDays, locale: locale)
    }

    /// Today and the six days before it; nil for a range shorter than a week.
    static func lastSevenDays(_ range: UsageRange, _ totals: [Double]) -> Double? {
        guard range.days >= 7, !totals.isEmpty else { return nil }
        return range.stepDays == 1 ? totals.suffix(7).reduce(0, +) : totals.last
    }

    static func count(_ x: Double, _ locale: Locale) -> String {
        x.formatted(.number.precision(.fractionLength(0...3)).locale(locale))
    }

    static func money(_ x: Double, _ code: String, _ locale: Locale) -> String {
        x.formatted(.currency(code: code).locale(locale))
    }
}

extension FigureStrength {
    /// What its measure is called: "Units", "Caffeine".
    var noun: String {
        switch unit {
        case .ukUnit: "Units"
        case .standardDrink: "Standard drinks"
        case .grams: "Grams of alcohol"
        case .mg: "Caffeine"
        }
    }

    /// Whole grams and milligrams; units and drinks to a tenth.
    func number(_ x: Double, _ locale: Locale) -> String {
        switch unit {
        case .grams, .mg: Int(x.rounded()).formatted(.number.locale(locale))
        case .ukUnit, .standardDrink:
            x.formatted(.number.precision(.fractionLength(1)).rounded(rule: .toNearestOrAwayFromZero).locale(locale))
        }
    }

    func word(_ x: Double) -> String {
        switch unit {
        case .ukUnit: x == 1 ? "unit" : "units"
        case .standardDrink: x == 1 ? "standard drink" : "standard drinks"
        case .grams: "g"
        case .mg: "mg"
        }
    }

    /// "568 ml at 4.5%", "95 mg".
    func serving(_ locale: Locale) -> String? {
        if unit == .mg { return caffeineMg.map { "\(TrendsStats.count($0, locale)) mg" } }
        guard let servingMl else { return nil }
        return "\(TrendsStats.count(servingMl, locale)) ml" + (abv.map { " at \(TrendsStats.count($0, locale))%" } ?? "")
    }
}
