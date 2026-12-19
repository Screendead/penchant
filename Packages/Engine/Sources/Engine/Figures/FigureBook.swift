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

    public init(
        info: HabitInfo, name: String, category: String, costPerUnit: Double? = nil, currency: String? = nil,
        unitLabel: String
    ) {
        self.info = info
        self.name = name
        self.category = category
        self.costPerUnit = costPerUnit
        self.currency = currency
        self.unitLabel = unitLabel
    }

    public init(habit: Habit) {
        self.init(
            info: HabitInfo(habit: habit), name: habit.name, category: habit.category.rawValue,
            costPerUnit: habit.costPerUnit, currency: habit.currency, unitLabel: habit.unitLabel ?? habit.unit.rawValue)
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
/// journal's day model. Spend, units and group totals have no Dart counterpart (Trends draws `measureOf` alone).
public struct FigureBook: Sendable {
    /// The longest range drawn a bucket a day; past it, a bucket a week.
    public static let dailyStepMaxDays = 92
    /// The shortest whole-journal range.
    public static let minimumDays = 7

    public let days: JournalDays
    public let habits: [FigureHabit]
    public let today: DayKey

    public init(days: JournalDays, habits: [FigureHabit], today: DayKey) {
        self.days = days
        self.habits = habits
        self.today = today
    }

    public var figures: Figures { Figures(dayModel: days.dayModel) }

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

    /// The series' uses in journal order, each carrying the series' measure: `measureOf` for count and units, times
    /// the habit's price for spend (a habit with no price is left out).
    public func uses(_ series: ChartSpec.Series) -> [HabitUse] {
        let ids = Set(habitIDs(series))
        let price = Dictionary(uniqueKeysWithValues: habits.map { ($0.id, $0.costPerUnit) })
        return days.uses.compactMap { use in
            guard ids.contains(use.habitID) else { return nil }
            let factor: Double
            switch series.measure {
            case .count, .units: factor = 1
            case .spend:
                guard let p = price[use.habitID] ?? nil else { return nil }
                factor = p
            }
            return HabitUse(
                habitID: use.habitID, at: use.at, measure: use.measure * factor, triggers: use.triggers,
                caughtUp: use.caughtUp)
        }
    }

    /// `rangeDays` back from today, or from the series' first day (its first use or creation) for the whole journal.
    public func range(_ rangeDays: Int?, _ series: [ChartSpec.Series]) -> UsageRange {
        let n = rangeDays ?? wholeDays(series)
        let days = max(1, n)
        return UsageRange(today: today, rangeDays: days, stepDays: days > Self.dailyStepMaxDays ? 7 : 1)
    }

    private func wholeDays(_ series: [ChartSpec.Series]) -> Int {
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
                         caughtUp: $0.caughtUp)
            })
    }

    static let mergedID = "~series"

    public func value(_ id: FigureID, _ series: ChartSpec.Series, rangeDays: Int?, at now: Date) -> FigureValue {
        let range = range(rangeDays, [series])
        let uses = uses(series)
        switch id {
        case .rangeTotal, .unitsTotal, .spend:
            return .amount(Figures.usageStats(range, figures.bucketTotals(range, uses)).total)
        case .dailyAverage:
            let total = Figures.usageStats(range, figures.bucketTotals(range, uses)).total
            return .amount(total / Double(range.days))
        case .peakDay:
            let daily = UsageRange(today: today, rangeDays: range.days, stepDays: 1)
            let totals = figures.bucketTotals(daily, uses)
            let peak = Figures.usageStats(daily, totals).peakIndex
            return .peakDay(daily.bucketStart(peak), totals.isEmpty ? 0 : totals[peak])
        case .groupTotals:
            return .groups(groupTotals(range, measure: series.measure))
        case .hourProfile:
            return .hours(figures.hourProfile(range, uses))
        case .weekdayGrid:
            return .week(figures.weekdayHours(range, uses))
        case .triggerShares:
            return .shares(figures.triggerShares(range, uses))
        case .comparison:
            return .comparison(merged(series).plainComparison(Self.mergedID, span: range.start...today))
        case .usualByNow:
            return .byNow(merged(series).usualByNow(Self.mergedID, at: now))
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
