import Foundation
import Store

/// The plan's shared day model (`insights-and-models.md` section 2). Named apart from `DayModel`, the zone's
/// instant-to-day conversion it is built on.
public protocol JournalDayModel {
    /// The day a use counts on: before 05:00 it belongs to the evening before; a caught-up use keeps its calendar day.
    func day(of use: HabitUse) -> DayKey
    /// First day used to last, on calendar days; nil when never used. Days outside never count as "without".
    func span(of habit: String) -> ClosedRange<DayKey>?
    /// The habit's total on a day, counted as the model's `counting` says.
    func total(_ habit: String, on day: DayKey) -> Double
    /// The week holding `weekOf` (Monday to Sunday) and the mean of the four weeks before it the habit existed for.
    func usual(_ habit: String, weekOf: DayKey) -> Usual
    /// The median measure logged by this clock time on the same weekday over the last 8 weeks; nil under 4 such days.
    func usualByNow(_ habit: String, at: Date) -> Double?
}

/// A habit's week against the weeks before it.
public struct Usual: Hashable, Sendable {
    /// The weeks before it reaches back over.
    public static let priorWeeks = 4

    /// The Monday the week starts.
    public let week: DayKey
    /// The totals of the four weeks before and then the week itself, oldest first.
    public let weeks: [Double]
    /// The mean of the earlier weeks the habit existed for any part of, or that hold uses; nil when none did.
    public let value: Double?

    public var total: Double { weeks.last! }
}

/// The day model over one journal. Uses keep the journal's order, which every sum follows.
public struct JournalDays: JournalDayModel, Sendable {
    public let dayModel: DayModel
    public let habits: [HabitInfo]
    public let uses: [HabitUse]
    /// The day every total, range total and usual here counts a use on. `span(of:)`, `lateDayTotal` and `usualByNow`
    /// do not follow it: first and last use are calendar days, and the by-now figure is Today's tally.
    public let counting: DayCounting

    private let totals: [String: [DayKey: Double]]
    private let lateTotals: [String: [DayKey: Double]]
    private let spans: [String: ClosedRange<DayKey>]

    public init(dayModel: DayModel, habits: [HabitInfo], uses: [HabitUse], counting: DayCounting = .calendar) {
        self.dayModel = dayModel
        self.habits = habits
        self.uses = uses
        self.counting = counting
        var totals: [String: [DayKey: Double]] = [:]
        var lateTotals: [String: [DayKey: Double]] = [:]
        var spans: [String: ClosedRange<DayKey>] = [:]
        for use in uses {
            if totals[use.habitID] == nil { totals[use.habitID] = [:] }
            // A zero entry (legacy data has them) adds nothing and moves no first or last day.
            guard use.measure > 0 else { continue }
            let day = dayModel.day(containing: use.at)
            totals[use.habitID]![dayModel.day(of: use, counting: counting), default: 0] += use.measure
            lateTotals[use.habitID, default: [:]][dayModel.day(of: use), default: 0] += use.measure
            let span = spans[use.habitID]
            spans[use.habitID] = span.map { min($0.lowerBound, day)...max($0.upperBound, day) } ?? day...day
        }
        self.totals = totals
        self.lateTotals = lateTotals
        self.spans = spans
    }

    /// Every habit with an entry, including one whose entries are all zero.
    public var habitIDs: Set<String> { Set(totals.keys) }

    public func uses(of habit: String) -> [HabitUse] { uses.filter { $0.habitID == habit } }

    public func day(of use: HabitUse) -> DayKey { dayModel.day(of: use) }

    public func span(of habit: String) -> ClosedRange<DayKey>? { spans[habit] }

    public func total(_ habit: String, on day: DayKey) -> Double { totals[habit]?[day] ?? 0 }

    /// The habit's total over the uses counting on `day` (`day(of:)`).
    public func lateDayTotal(_ habit: String, on day: DayKey) -> Double { lateTotals[habit]?[day] ?? 0 }

    public func usual(_ habit: String, weekOf: DayKey) -> Usual {
        let monday = weekOf.monday
        let prior = usual(habit, before: monday)
        return Usual(week: monday, weeks: prior.weeks + [weekTotal(habit, from: monday)], value: prior.value)
    }

    /// The four whole weeks before `start` (7-day blocks ending the day before it, oldest first) and their mean
    /// over the weeks the habit existed for any part of or that hold uses; nil when none did. The one place a usual
    /// is computed.
    public func usual(_ habit: String, before start: DayKey) -> (weeks: [Double], value: Double?) {
        let first = start.adding(days: -7 * Usual.priorWeeks)
        var weeks = [Double](repeating: 0, count: Usual.priorWeeks)
        for use in uses where use.habitID == habit {
            let day = dayModel.day(of: use, counting: counting)
            guard day >= first, day < start else { continue }
            weeks[first.days(to: day) / 7] += use.measure
        }
        let created = habits.first { $0.id == habit }.map { dayModel.day(containing: $0.createdAt) }
        var sum: Double = 0
        var counted = 0
        for i in 0..<Usual.priorWeeks {
            // A week the habit existed for any part of; one with uses counts whatever its creation date says.
            let nextStart = first.adding(days: 7 * (i + 1))
            if weeks[i] > 0 || created.map({ $0 < nextStart }) ?? false {
                sum += weeks[i]
                counted += 1
            }
        }
        return (weeks, counted == 0 ? nil : sum / Double(counted))
    }

    /// The habit's total over the days from `from` through `through`, counted as `counting` says.
    public func total(_ habit: String, from: DayKey, through: DayKey) -> Double {
        var sum: Double = 0
        for use in uses where use.habitID == habit {
            let day = dayModel.day(of: use, counting: counting)
            if day >= from, day <= through { sum += use.measure }
        }
        return sum
    }

    private func weekTotal(_ habit: String, from monday: DayKey) -> Double {
        total(habit, from: monday, through: monday.adding(days: 6))
    }

    /// The weeks `usualByNow` looks back over, and the fewest days it needs.
    public static let byNowWeeks = 8
    public static let byNowMinimumDays = 4

    /// Same weekday, each of the 8 weeks before `at`'s calendar day, counting only days on or after the habit's first
    /// use (a day before it is not a day "without"). Each day's figure is the measure logged that calendar day at or
    /// before `at`'s clock minute. Calendar days, as Today's tally counts them, so a 01:00 use counts on its own day.
    public func usualByNow(_ habit: String, at: Date) -> Double? {
        guard let first = spans[habit]?.lowerBound else { return nil }
        let today = dayModel.day(containing: at)
        let now = dayModel.clockMinutes(of: at)
        let days = (1...Self.byNowWeeks).map { today.adding(days: -7 * $0) }.filter { $0 >= first }
        guard days.count >= Self.byNowMinimumDays else { return nil }
        var byDay = [DayKey: Double](uniqueKeysWithValues: days.map { ($0, 0) })
        for use in uses where use.habitID == habit && use.measure > 0 {
            let day = dayModel.day(containing: use.at)
            guard byDay[day] != nil, dayModel.clockMinutes(of: use.at) <= now else { continue }
            byDay[day]! += use.measure
        }
        return median(byDay.values.sorted())
    }
}

func median(_ sorted: [Double]) -> Double? {
    guard !sorted.isEmpty else { return nil }
    let mid = sorted.count / 2
    return sorted.count % 2 == 1 ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2
}
