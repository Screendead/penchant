import Foundation
import Store

/// The days a Trends chart covers, from `start` to the end of today, in buckets of `stepDays` days. The frozen app's
/// `lib/data/usage_series.dart`; every operation keeps its order so the doubles match bit for bit.
public struct UsageRange: Hashable, Sendable {
    /// The most buckets the moving average may span.
    public static let maxSmoothingWindow = 30
    /// The most days the hour profile and weekday grid look back over.
    public static let hourProfileMaxDays = 90

    public let start: DayKey
    public let days: Int
    public let stepDays: Int

    /// `rangeDays` rounded down to whole buckets (a 30-day weekly range covers 28), so no bucket is short.
    public init(today: DayKey, rangeDays: Int, stepDays: Int) {
        let days = max(stepDays, rangeDays / stepDays * stepDays)
        self.start = today.adding(days: 1 - days)
        self.days = days
        self.stepDays = stepDays
    }

    public var bucketCount: Int { days / stepDays }
    /// Exclusive: the day after the last.
    public var end: DayKey { start.adding(days: days) }

    public func bucketStart(_ index: Int) -> DayKey { start.adding(days: index * stepDays) }

    /// The bucket holding `day`, or nil outside the range.
    public func bucket(of day: DayKey) -> Int? {
        let offset = start.days(to: day)
        guard offset >= 0, offset < days else { return nil }
        return bucketCount - 1 - (days - 1 - offset) / stepDays
    }

    /// The last `hourProfileMaxDays` days, or all of a shorter range.
    public var hourProfileStart: DayKey { end.adding(days: -min(days, Self.hourProfileMaxDays)) }

    /// The window the average starts at: a week of days, or four weeks.
    public static func defaultWindow(stepDays: Int) -> Int { stepDays == 1 ? 7 : 4 }

    /// Past this many buckets bars would touch, so a chart draws its average alone, as a curve.
    public static let mostBars = 100

    /// The window a chart averages over until one is picked. A curve's rises and falls some two dozen times at most
    /// across the chart, over whole weeks where a bucket is a day, so no weekday shows as a tooth.
    public static func automaticWindow(stepDays: Int, bucketCount: Int) -> Int {
        guard bucketCount > mostBars else { return effectiveWindow(defaultWindow(stepDays: stepDays), bucketCount: bucketCount) }
        let unit = stepDays == 1 ? 7 : 1
        return max(4, Int((Double(bucketCount) / 26 / Double(unit)).rounded(.up)) * unit)
    }

    /// The longest window that can be picked for `bucketCount` buckets.
    public static func longestWindow(bucketCount: Int) -> Int { effectiveWindow(maxSmoothingWindow, bucketCount: bucketCount) }

    /// The window applied: the one picked, within what `bucketCount` buckets allow.
    public static func effectiveWindow(_ picked: Int, bucketCount: Int) -> Int {
        min(max(picked, 1), max(1, min(maxSmoothingWindow, bucketCount)))
    }
}

public struct UsageStats: Hashable, Sendable {
    public let total: Double
    /// Per day for a daily range, per bucket for a weekly one.
    public let average: Double
    /// The first bucket holding the most.
    public let peakIndex: Int
}

public struct HourProfile: Hashable, Sendable {
    /// The measure logged in each local hour, 0 to 23.
    public let hours: [Double]
    public let total: Double
    /// The first of the three hours in a row, wrapping past midnight, that hold the most; the earliest on a tie.
    public let busiestStart: Int
    /// The share logged before noon, rounded to a whole percent.
    public let beforeNoonPercent: Int
}

public struct WeekdayHours: Hashable, Sendable {
    /// [weekday][hour], Monday first: the average measure logged in that hour on one such day of the window.
    public let cells: [[Double]]
    /// Each weekday's average total, Monday first.
    public let days: [Double]
    public let total: Double
    /// 0 for Monday; the earliest on a tie.
    public let busiestDay: Int
}

/// The figure functions over one habit's uses. Callers pass one habit's uses in journal order.
public struct Figures: Sendable {
    public let dayModel: DayModel
    public let counting: DayCounting

    public init(dayModel: DayModel, counting: DayCounting = .calendar) {
        self.dayModel = dayModel
        self.counting = counting
    }

    /// The total measure in each bucket of `range`, each use on the day `counting` gives it.
    public func bucketTotals(_ range: UsageRange, _ uses: [HabitUse]) -> [Double] {
        var totals = [Double](repeating: 0, count: range.bucketCount)
        for use in uses {
            if let b = range.bucket(of: dayModel.day(of: use, counting: counting)) { totals[b] += use.measure }
        }
        return totals
    }

    /// How much of `day`'s total was logged after midnight and counted back to it; 0 under calendar counting. The
    /// readout of a day opened from a chart names it: "4 glasses, 1 after midnight counted to this evening".
    public func afterMidnight(on day: DayKey, _ uses: [HabitUse]) -> Double {
        guard counting == .evening else { return 0 }
        return uses.reduce(0) { sum, use in
            dayModel.day(of: use) == day && dayModel.day(containing: use.at) != day ? sum + use.measure : sum
        }
    }

    /// The trailing average over `window` buckets; the first buckets average over what there is.
    public static func movingAverage(_ values: [Double], window: Int) -> [Double] {
        let span = min(max(window, 1), max(1, values.count))
        if span == 1 { return values }
        var averages = [Double](repeating: 0, count: values.count)
        var sum: Double = 0
        for i in values.indices {
            sum += values[i]
            if i >= span { sum -= values[i - span] }
            averages[i] = sum / Double(min(i + 1, span))
        }
        return averages
    }

    public static func usageStats(_ range: UsageRange, _ totals: [Double]) -> UsageStats {
        var total: Double = 0
        var peak = 0
        for i in totals.indices {
            total += totals[i]
            if totals[i] > totals[peak] { peak = i }
        }
        let per = range.stepDays == 1 ? range.days : totals.count
        return UsageStats(total: total, average: per == 0 ? 0 : total / Double(per), peakIndex: peak)
    }

    /// When in the day the uses fall, over `range.hourProfileStart` to its end, or over the whole range when not
    /// `capped`. The default keeps Dart's 90-day cap, which the known-answer vectors pin.
    public func hourProfile(_ range: UsageRange, _ uses: [HabitUse], capped: Bool = true) -> HourProfile {
        let start = capped ? range.hourProfileStart : range.start, end = range.end
        var hours = [Double](repeating: 0, count: 24)
        for use in uses {
            let day = dayModel.day(containing: use.at)
            guard day >= start, day < end else { continue }
            hours[dayModel.clockMinutes(of: use.at) / 60] += use.measure
        }
        let total = hours.reduce(0, +)
        let morning = hours[0..<12].reduce(0, +)
        return HourProfile(
            hours: hours, total: total, busiestStart: Self.busiestStart(hours),
            beforeNoonPercent: total == 0 ? 0 : Int((morning / total * 100).rounded()))
    }

    /// The first of the three hours in a row, wrapping past midnight, that hold the most; the earliest on a tie.
    public static func busiestStart(_ hours: [Double]) -> Int {
        var start = 0, most: Double = -1
        for h in 0..<24 {
            let sum: Double = hours[h] + hours[(h + 1) % 24] + hours[(h + 2) % 24]
            if sum > most { (start, most) = (h, sum) }
        }
        return start
    }

    /// When in the week the uses fall, over the hour profile's days. Each weekday is averaged over how often it
    /// falls in the window, since 30 days hold five of some weekdays and four of others. `capped` as `hourProfile`.
    public func weekdayHours(_ range: UsageRange, _ uses: [HabitUse], capped: Bool = true) -> WeekdayHours {
        let start = capped ? range.hourProfileStart : range.start, end = range.end
        var occurrences = [Int](repeating: 0, count: 7)
        var d = start
        while d < end {
            occurrences[d.weekdayIndex] += 1
            d = d.adding(days: 1)
        }
        var cells = [[Double]](repeating: [Double](repeating: 0, count: 24), count: 7)
        var total: Double = 0
        for use in uses {
            let day = dayModel.day(containing: use.at)
            guard day >= start, day < end else { continue }
            cells[day.weekdayIndex][dayModel.clockMinutes(of: use.at) / 60] += use.measure
            total += use.measure
        }
        var days = [Double](repeating: 0, count: 7)
        var busiestDay = 0
        for w in 0..<7 {
            let n = Double(max(1, occurrences[w]))
            for h in 0..<24 {
                cells[w][h] /= n
                days[w] += cells[w][h]
            }
            if days[w] > days[busiestDay] { busiestDay = w }
        }
        return WeekdayHours(cells: cells, days: days, total: total, busiestDay: busiestDay)
    }
}
