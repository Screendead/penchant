import Foundation
import Store

/// What the figure registry needs of a habit beyond `HabitInfo`.
public struct FigureHabit: Hashable, Sendable {
    public let info: HabitInfo
    public let name: String
    public let category: String
    public let costPerUnit: Double?
    public let currency: String?
    /// The plural unit label, as the habit's tiles show it.
    public let unitLabel: String
    /// The unit label for one: "glass" beside "glasses".
    public let unitSingular: String
    /// The unit underneath the label ("drink" under "glasses"); habits whose labels differ total under it.
    public let baseUnit: String?
    /// What the `units` measure counts; without one, `units` counts as `count` does.
    public let strength: FigureStrength?

    public init(
        info: HabitInfo, name: String, category: String, costPerUnit: Double? = nil, currency: String? = nil,
        unitLabel: String, unitSingular: String? = nil, baseUnit: String? = nil,
        strength: FigureStrength? = nil
    ) {
        self.info = info
        self.name = name
        self.category = category
        self.costPerUnit = costPerUnit
        self.currency = currency
        self.unitLabel = unitLabel
        self.unitSingular = unitSingular ?? unitLabel
        self.baseUnit = baseUnit
        self.strength = strength
    }

    public init(habit: Habit) {
        self.init(
            info: HabitInfo(habit: habit), name: habit.name, category: habit.category.rawValue,
            costPerUnit: habit.costPerUnit, currency: habit.currency, unitLabel: habit.unitLabel ?? habit.unit.rawValue + "s",
            unitSingular: habit.unitLabel.map { habit.unitSingular ?? $0 } ?? habit.unit.rawValue, baseUnit: habit.unit.rawValue,
            strength: habit.strength.map(FigureStrength.init))
    }

    public var id: String { info.id }
}

public struct GroupTotal: Hashable, Sendable {
    public let category: String
    public let total: Double

    public init(category: String, total: Double) {
        self.category = category
        self.total = total
    }
}

/// One day's value of a series that is a level, not a count: a mood score or a weight, already reduced to the day.
public struct DayValue: Hashable, Sendable {
    public let day: DayKey
    public let value: Double

    public init(day: DayKey, value: Double) {
        self.day = day
        self.value = value
    }
}

/// One `FigureID`'s result.
public enum FigureValue: Hashable, Sendable {
    /// rangeTotal, dailyAverage, unitsTotal, spend.
    case amount(Double)
    case peakDay(DayKey, Double)
    case groups([GroupTotal])
    case hours(HourProfile)
    case week(WeekdayHours)
    case shares(TriggerShares)
    case comparison(Comparison)
    /// Nil under the four same-weekdays `usualByNow` needs.
    case byNow(Double?)
}

/// The registry behind `stat` and `chart` blocks and Trends: each `FigureID` over one series and a range, from the
/// journal's day model, checked against `fixtures/known-answers/29-figure-registry.json`.
public struct FigureBook: Sendable {
    /// The longest range drawn a bucket a day; past it, a bucket a week.
    public static let dailyStepMaxDays = 92
    /// The shortest whole-journal range.
    public static let minimumDays = 7

    public let days: JournalDays
    public let habits: [FigureHabit]
    public let today: DayKey
    /// One value a day, oldest first; a day with nothing logged is absent, never zero.
    public let moods: [DayValue]
    public let weights: [DayValue]

    public init(
        days: JournalDays, habits: [FigureHabit], today: DayKey, moods: [DayValue] = [], weights: [DayValue] = []
    ) {
        self.days = days
        self.habits = habits
        self.today = today
        self.moods = moods
        self.weights = weights
    }

    /// The day values a mood or weight series reads; empty for the other kinds.
    public func levels(_ series: ChartSpec.Series) -> [DayValue] {
        switch series.kind {
        case .mood: moods
        case .weight: weights
        case .habit, .category: []
        }
    }

    /// Each bucket's mean of the days that have a value; nil where none has.
    public func levelMeans(_ range: UsageRange, _ values: [DayValue]) -> [Double?] {
        var sums = [Double](repeating: 0, count: range.bucketCount)
        var counts = [Int](repeating: 0, count: range.bucketCount)
        for v in values {
            guard let b = range.bucket(of: v.day) else { continue }
            sums[b] += v.value
            counts[b] += 1
        }
        return zip(sums, counts).map { $1 == 0 ? nil : $0 / Double($1) }
    }

    /// Each weekday's mean (Monday first) of the range's days that have a value; nil where none has.
    public func levelWeekdays(_ range: UsageRange, _ values: [DayValue]) -> [Double?] {
        var sums = [Double](repeating: 0, count: 7)
        var counts = [Int](repeating: 0, count: 7)
        for v in values where range.bucket(of: v.day) != nil {
            sums[v.day.weekdayIndex] += v.value
            counts[v.day.weekdayIndex] += 1
        }
        return zip(sums, counts).map { $1 == 0 ? nil : $0 / Double($1) }
    }

    /// Counts as `days` does, so a chart's buckets and its comparison line agree.
    public var figures: Figures { Figures(dayModel: days.dayModel, counting: days.counting) }

    /// The habits a series reads; empty for kinds the journal's uses do not hold (mood, weight).
    public func habitIDs(_ series: ChartSpec.Series) -> [String] {
        switch series.kind {
        case .habit:
            return habits.filter { $0.id == series.id }.map(\.id)
        case .category:
            return habits.filter { $0.category == series.id }.map(\.id)
        case .mood, .weight:
            return []
        }
    }

    /// The series' uses in journal order, each carrying the series' measure: `measureOf` for count; the strength's
    /// units for units (a use with no strength left out; a habit with none counts `measureOf` alone, and is left out
    /// of a group, which never adds unlike units); times the habit's price for spend (a habit with no price is left
    /// out).
    public func uses(_ series: ChartSpec.Series) -> [HabitUse] {
        let ids = Set(habitIDs(series))
        let byID = Dictionary(habits.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return days.uses.compactMap { use in
            guard ids.contains(use.habitID) else { return nil }
            let measure: Double
            switch series.measure {
            case .count: measure = use.measure
            case .units:
                if let strength = byID[use.habitID]?.strength {
                    guard let units = strength.of(use) else { return nil }
                    measure = units
                } else {
                    guard series.kind == .habit else { return nil }
                    measure = use.measure
                }
            case .spend:
                guard let p = byID[use.habitID]?.costPerUnit else { return nil }
                measure = use.measure * p
            }
            return HabitUse(
                habitID: use.habitID, at: use.at, measure: measure, triggers: use.triggers, caughtUp: use.caughtUp,
                abv: use.abv, caffeineMg: use.caffeineMg)
        }
    }

    /// `rangeDays` back from today, or from the series' first day (its first use or creation) for the whole journal.
    /// `bucket` nil: a bucket a day up to `dailyStepMaxDays`, then a week.
    public func range(_ rangeDays: Int?, _ series: [ChartSpec.Series], bucket: ChartSpec.Bucket? = nil) -> UsageRange {
        let n = rangeDays ?? wholeDays(series)
        let days = max(1, n)
        let step = bucket.map { $0 == .week ? 7 : 1 } ?? (days > Self.dailyStepMaxDays ? 7 : 1)
        // A range drops the part-week it begins with. The whole journal must not lose its first days, so its first week
        // runs from before them.
        return UsageRange(today: today, rangeDays: rangeDays == nil ? (days + step - 1) / step * step : days, stepDays: step)
    }

    /// The days an average divides by: the range's own, less what the whole journal's first week holds from before it.
    func averagedDays(_ rangeDays: Int?, _ series: [ChartSpec.Series], _ range: UsageRange) -> Int {
        rangeDays == nil ? min(range.days, wholeDays(series)) : range.days
    }

    /// The days the whole journal of `series` holds, its first day to today.
    func wholeDays(_ series: [ChartSpec.Series]) -> Int {
        let starts = series.flatMap(habitIDs).compactMap { days.startDay(of: $0) }
        guard let first = starts.min() else { return Self.minimumDays }
        return max(Self.minimumDays, first.days(to: today) + 1)
    }

    /// The series as one habit, so the day model's usual and usual-by-now read a category or a spend as they read a
    /// habit. Its creation is the earliest of its habits'.
    func merged(_ series: ChartSpec.Series) -> JournalDays {
        let ids = Set(habitIDs(series))
        let created = habits.filter { ids.contains($0.id) }.map(\.info.createdAt).min() ?? .distantFuture
        return JournalDays(
            dayModel: days.dayModel, habits: [HabitInfo(id: Self.mergedID, createdAt: created, archived: false)],
            uses: uses(series).map {
                HabitUse(habitID: Self.mergedID, at: $0.at, measure: $0.measure, triggers: $0.triggers,
                         caughtUp: $0.caughtUp, abv: $0.abv, caffeineMg: $0.caffeineMg)
            }, counting: days.counting)
    }

    static let mergedID = "~series"

    /// The series less any whose habits the ones before it already hold, so a habit is not counted twice.
    func distinct(_ series: [ChartSpec.Series]) -> [ChartSpec.Series] {
        var seen = Set<String>()
        var picked: [ChartSpec.Series] = []
        for s in series where !Set(habitIDs(s)).isSubset(of: seen) {
            seen.formUnion(habitIDs(s))
            picked.append(s)
        }
        return picked
    }

    /// The series' total over the range read against their usual, as though they were one habit.
    public func comparison(_ series: [ChartSpec.Series], rangeDays: Int?) -> Comparison {
        let range = range(rangeDays, series)
        let picked = distinct(series)
        let ids = Set(picked.flatMap(habitIDs))
        let created = habits.filter { ids.contains($0.id) }.map(\.info.createdAt).min() ?? .distantFuture
        let merged = JournalDays(
            dayModel: days.dayModel, habits: [HabitInfo(id: Self.mergedID, createdAt: created, archived: false)],
            uses: picked.flatMap(uses).sorted { $0.at < $1.at }.map {
                HabitUse(habitID: Self.mergedID, at: $0.at, measure: $0.measure, triggers: $0.triggers,
                         caughtUp: $0.caughtUp, abv: $0.abv, caffeineMg: $0.caffeineMg)
            }, counting: days.counting)
        return merged.plainComparison(Self.mergedID, span: today.adding(days: 1 - averagedDays(rangeDays, series, range))...today)
    }

    public func value(_ id: FigureID, _ series: ChartSpec.Series, rangeDays: Int?, at now: Date) -> FigureValue {
        let range = range(rangeDays, [series])
        let uses = uses(series)
        switch id {
        case .rangeTotal:
            return .amount(Figures.usageStats(range, figures.bucketTotals(range, uses)).total)
        case .unitsTotal:
            var units = series
            units.measure = .units
            return .amount(Figures.usageStats(range, figures.bucketTotals(range, self.uses(units))).total)
        case .spend:
            return .amount(spend(range, series))
        case .dailyAverage:
            let total = Figures.usageStats(range, figures.bucketTotals(range, uses)).total
            return .amount(total / Double(averagedDays(rangeDays, [series], range)))
        case .peakDay:
            let daily = UsageRange(today: today, rangeDays: range.days, stepDays: 1)
            let totals = figures.bucketTotals(daily, uses)
            let peak = Figures.usageStats(daily, totals).peakIndex
            return .peakDay(daily.bucketStart(peak), totals.isEmpty ? 0 : totals[peak])
        case .groupTotals:
            return .groups(groupTotals(range, measure: series.measure))
        case .hourProfile:
            return .hours(figures.hourProfile(range, uses, capped: false))
        case .weekdayGrid:
            return .week(figures.weekdayHours(range, uses, capped: false))
        case .triggerShares:
            return .shares(figures.triggerShares(range, uses))
        case .comparison:
            let start = today.adding(days: 1 - averagedDays(rangeDays, [series], range))
            return .comparison(merged(series).plainComparison(Self.mergedID, span: start...today))
        case .usualByNow:
            return .byNow(merged(series).usualByNow(Self.mergedID, at: now))
        }
    }

    /// Each priced habit's count over the range times its price (Dart's `spendOf`), summed over the series' habits.
    public func spend(_ range: UsageRange, _ series: ChartSpec.Series) -> Double {
        let ids = habitIDs(series)
        return habits.filter { ids.contains($0.id) }.reduce(0) { sum, habit in
            guard let price = habit.costPerUnit else { return sum }
            let total = Figures.usageStats(
                range, figures.bucketTotals(range, uses(ChartSpec.Series(.habit, id: habit.id)))).total
            return sum + total * price
        }
    }

    /// Each category's total over the range, in the order its first habit was made.
    public func groupTotals(_ range: UsageRange, measure: ChartSpec.Series.Measure) -> [GroupTotal] {
        var order: [String] = []
        for habit in habits where !order.contains(habit.category) { order.append(habit.category) }
        return order.map { category in
            let uses = uses(ChartSpec.Series(.category, id: category, measure: measure))
            return GroupTotal(category: category, total: figures.bucketTotals(range, uses).reduce(0, +))
        }
    }
}
