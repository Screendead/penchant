import Foundation
import Store

// The year (`insights-and-models.md` section 9): cards computed on the phone, free, no coach. Brought across from
// the frozen app's `lib/year/year_data.dart` on master: a cover for the whole journal, then each habit, training
// and weigh-ins where there is enough to draw.

/// A month's per-day average over its days inside the span.
public struct YearMonth: Hashable, Sendable {
    /// 1 to 12.
    public let month: Int
    public let perDay: Double

    public init(month: Int, perDay: Double) {
        self.month = month
        self.perDay = perDay
    }
}

public struct HabitYear: Hashable, Sendable {
    public let id: String
    /// One total a day, 1 January first; zero outside the span.
    public let daily: [Double]
    /// Rounded to one decimal, so fractional amounts never show float dust.
    public let total: Double
    public let daysLogged: Int
    /// Nil when fewer than two months have `Year.monthFloorDays` days in the span, or every such month ties.
    public let busiest: YearMonth?
    public let quietest: YearMonth?
}

public struct TrainingYear: Hashable, Sendable {
    /// The plan's sessions logged as done; snacks are not sessions.
    public let sessions: Int
    /// Minutes the timed sessions took. A session with no start and finish and no Health workout counts no time,
    /// since its planned length is not how long it took.
    public let minutes: Int
    public let timed: Int
    public let first: DayKey
    /// Day of the year (0 for 1 January) of each one, in order.
    public let days: [Int]
    /// Minutes taken, else planned, by day of the year: how far each day's stroke reaches.
    public let minutesOn: [Int: Int]
}

public struct WeightYear: Hashable, Sendable {
    /// The year's weigh-ins, oldest first; at least two.
    public let all: [WeightMoment]
    /// Day of the year of each weigh-in, once per day.
    public let days: [Int]

    public var first: WeightMoment { all[0] }
    public var latest: WeightMoment { all[all.count - 1] }
}

/// The kinds of card the year shows, in order.
public enum YearCard: Hashable, Sendable {
    /// The whole journal: every habit as a ring, the days logged and the days with nothing.
    case journal
    case habit(HabitYear)
    case training(TrainingYear)
    case weight(WeightYear)
}

public struct YearSummary: Hashable, Sendable {
    public let year: Int
    /// 365 or 366.
    public let dayCount: Int
    /// The span's first day: 1 January, or the first entry's day when the journal began later in the year.
    public let start: DayKey
    /// The day after the span's last: tomorrow while the year is running.
    public let end: DayKey
    /// Days in the span with no entry for any habit.
    public let clearDays: Int
    /// Oldest habit first, each with at least `Year.habitFloorDays` days logged.
    public let habits: [HabitYear]
    public let training: TrainingYear?
    public let weight: WeightYear?

    public var yearStart: DayKey { DayKey(year: year, month: 1, day: 1)! }
    public var beganLate: Bool { start > yearStart }
    public var running: Bool { end < DayKey(year: year + 1, month: 1, day: 1)! }
    public var spanDays: Int { start.days(to: end) }
    /// Days in the span with an entry for any habit.
    public var daysLogged: Int { spanDays - clearDays }
    /// Day of the year of `day`, 0 for 1 January.
    public func index(_ day: DayKey) -> Int { yearStart.days(to: day) }

    public var cards: [YearCard] {
        var cards: [YearCard] = [.journal]
        cards += habits.map(YearCard.habit)
        if let training { cards.append(.training(training)) }
        if let weight { cards.append(.weight(weight)) }
        return cards
    }
}

public enum Year {
    /// A month counts for busiest or quietest only with this many of its days in the span, so a first week or the
    /// days of December so far never stand for a whole month.
    public static let monthFloorDays = 7
    /// A habit gets its own card from this many days with an entry.
    public static let habitFloorDays = 5
    public static let trainingFloorSessions = 3
    public static let weightFloor = 2

    /// The year whose cards are in season on `today`: from 1 December that year to 15 January the next.
    public static func inSeason(_ today: DayKey) -> Int? {
        if today.month == 12 { return today.year }
        if today.month == 1 && today.day <= 15 { return today.year - 1 }
        return nil
    }

    /// `year`'s cards from what the phone holds; nil when the year holds no entry. `journal` may hold the whole
    /// journal: entries of other years, of habits that are gone and from a clock ahead of today are left out. Each
    /// entry counts on its calendar day, as the frozen app's year did; a zero entry counts nowhere.
    public static func summary(
        _ year: Int, journal: JournalDays, today: DayKey, sessions: [SessionLog] = [], weighIns: [WeighIn] = []
    ) -> YearSummary? {
        guard let yearStart = DayKey(year: year, month: 1, day: 1), let next = DayKey(year: year + 1, month: 1, day: 1)
        else { return nil }
        let dayCount = yearStart.days(to: next)
        let end = min(today.adding(days: 1), next)
        let endIndex = yearStart.days(to: end)
        guard endIndex > 0 else { return nil }
        let model = journal.dayModel
        let known = Set(journal.habits.map(\.id))

        var daily: [String: [Double]] = [:]
        var anyEntry = [Bool](repeating: false, count: dayCount)
        var firstIndex: Int?
        for use in journal.uses where use.measure > 0 && known.contains(use.habitID) {
            let d = yearStart.days(to: model.day(containing: use.at))
            guard d >= 0, d < endIndex else { continue }
            daily[use.habitID, default: [Double](repeating: 0, count: dayCount)][d] += use.measure
            anyEntry[d] = true
            firstIndex = min(firstIndex ?? d, d)
        }
        guard let firstIndex else { return nil }

        var spanDaysIn = [Int](repeating: 0, count: 13)
        for d in firstIndex..<endIndex { spanDaysIn[yearStart.adding(days: d).month] += 1 }

        var habits: [HabitYear] = []
        for habit in journal.habits {
            guard let days = daily[habit.id] else { continue }
            let logged = days.filter { $0 > 0 }.count
            guard logged >= habitFloorDays else { continue }
            var monthTotal = [Double](repeating: 0, count: 13)
            var total: Double = 0
            for d in days.indices where days[d] > 0 {
                monthTotal[yearStart.adding(days: d).month] += days[d]
                total += days[d]
            }
            let months: [YearMonth] = (1...12).filter { spanDaysIn[$0] >= monthFloorDays }
                .map { YearMonth(month: $0, perDay: monthTotal[$0] / Double(spanDaysIn[$0])) }
            var busiest: YearMonth?
            var quietest: YearMonth?
            if months.count >= 2 {
                // The earlier month wins a tie, as the frozen app's reduce did.
                let top = months.reduce(months[0]) { $1.perDay > $0.perDay ? $1 : $0 }
                let low = months.reduce(months[0]) { $1.perDay < $0.perDay ? $1 : $0 }
                if top.perDay != low.perDay {
                    busiest = top
                    quietest = low
                }
            }
            habits.append(
                HabitYear(
                    id: habit.id, daily: days, total: (total * 10).rounded() / 10, daysLogged: logged, busiest: busiest,
                    quietest: quietest))
        }

        let clear = (firstIndex..<endIndex).filter { !anyEntry[$0] }.count
        return YearSummary(
            year: year, dayCount: dayCount, start: yearStart.adding(days: firstIndex), end: end, clearDays: clear,
            habits: habits, training: training(sessions, from: yearStart, to: end),
            weight: weight(weighIns, model: model, from: yearStart, to: end))
    }

    private static func training(_ logs: [SessionLog], from yearStart: DayKey, to end: DayKey) -> TrainingYear? {
        let done: [(log: SessionLog, day: DayKey)] = logs.compactMap { log in
            guard !log.isSnack, log.outcome == .done, let day = DayKey(parsing: log.plannedFor), day >= yearStart, day < end
            else { return nil }
            return (log, day)
        }
        guard done.count >= trainingFloorSessions else { return nil }
        var minutes = 0
        var timed = 0
        var minutesOn: [Int: Int] = [:]
        for (log, day) in done {
            let took = measuredMinutes(log)
            if let took {
                minutes += took
                timed += 1
            }
            minutesOn[yearStart.days(to: day), default: 0] += took ?? log.served?.minutes ?? 0
        }
        let days = done.map { yearStart.days(to: $0.day) }.sorted()
        return TrainingYear(
            sessions: done.count, minutes: minutes, timed: timed, first: yearStart.adding(days: days[0]), days: days,
            minutesOn: minutesOn)
    }

    /// How long a session took: from Start to saved when that is 1 to 600 minutes, else its Health workout.
    static func measuredMinutes(_ log: SessionLog) -> Int? {
        if let start = log.startedAtMs, let end = log.loggedAtMs, end > start {
            let m = Int((Double(end - start) / 60_000).rounded())
            if (1...600).contains(m) { return m }
        }
        return log.heart?.minutes
    }

    private static func weight(_ all: [WeighIn], model: DayModel, from yearStart: DayKey, to end: DayKey) -> WeightYear? {
        let inYear: [(moment: WeightMoment, day: DayKey)] = all.compactMap { w in
            let at = Date(timeIntervalSince1970: Double(w.atMs) / 1000)
            let day = model.day(containing: at)
            return day >= yearStart && day < end ? (WeightMoment(at: at, kg: w.kg), day) : nil
        }
        .sorted { $0.moment.at < $1.moment.at }
        guard inYear.count >= weightFloor else { return nil }
        var days: [Int] = []
        for (_, day) in inYear where days.last != yearStart.days(to: day) { days.append(yearStart.days(to: day)) }
        return WeightYear(all: inYear.map(\.moment), days: days)
    }
}
