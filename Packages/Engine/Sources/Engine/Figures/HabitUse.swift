import Foundation
import Store

/// One logged use of a habit, as the figures read it.
public struct HabitUse: Hashable, Sendable {
    public let habitID: String
    public let at: Date
    /// The store's `measureOf`: the amount when the quantity agrees with it, else the quantity.
    public let measure: Double
    /// As stored; empty when untagged or locked.
    public let triggers: [String]
    /// Logged for an earlier day: the day is what the person recalled, the time of day a guess.
    public let caughtUp: Bool
    /// The entry's own strength, overriding the habit's.
    public let abv: Double?
    public let caffeineMg: Double?

    public init(
        habitID: String, at: Date, measure: Double, triggers: [String] = [], caughtUp: Bool = false,
        abv: Double? = nil, caffeineMg: Double? = nil
    ) {
        self.habitID = habitID
        self.at = at
        self.measure = measure
        self.triggers = triggers
        self.caughtUp = caughtUp
        self.abv = abv
        self.caffeineMg = caffeineMg
    }

    public init(entry: Entry) {
        self.init(
            habitID: entry.viceID,
            at: entry.createdAt.date,
            measure: Measure(quantity: Int(entry.quantity), amount: entry.amount).value,
            triggers: entry.content.triggers,
            caughtUp: entry.content.loggedVia == .caughtUp,
            abv: entry.content.abv, caffeineMg: entry.content.caffeineMg)
    }
}

/// What the figures need of a habit.
public struct HabitInfo: Hashable, Sendable {
    public let id: String
    public let createdAt: Date
    public let archived: Bool

    public init(id: String, createdAt: Date, archived: Bool) {
        self.id = id
        self.createdAt = createdAt
        self.archived = archived
    }

    public init(habit: Habit) {
        self.init(id: habit.id, createdAt: habit.createdAt.date, archived: habit.archived)
    }
}

extension Timestamp {
    var date: Date { Date(timeIntervalSince1970: Double(seconds) + Double(nanoseconds) / 1_000_000_000) }
}

extension DayKey {
    /// 0 for Monday through 6 for Sunday.
    public var weekdayIndex: Int {
        // 1970-01-01 was a Thursday.
        let n = DayKey(year: 1970, month: 1, day: 1)!.days(to: self) + 3
        return ((n % 7) + 7) % 7
    }

    /// The Monday starting this day's week.
    public var monday: DayKey { adding(days: -weekdayIndex) }
}

/// Which day a use adds to in a total.
public enum DayCounting: Sendable {
    /// Its calendar day: Today's tally and dial, and the frozen app's Trends, whose vectors pin it.
    case calendar
    /// `DayModel.day(of:)`: before 05:00 it counts to the evening before. Trends, a habit's page, the report and the
    /// coach's figures all count this way, so one night reads the same on each.
    case evening
}

extension DayModel {
    /// The day a use counts on: `lateDay(of:)` its time, or for a caught-up use its calendar day, since only the hour
    /// that would move it is guessed.
    public func day(of use: HabitUse) -> DayKey {
        use.caughtUp ? day(containing: use.at) : lateDay(of: use.at)
    }

    /// The one place a total picks a use's day. The hour profile and weekday grid never call this: they plot when
    /// things happen, on the clock.
    public func day(of use: HabitUse, counting: DayCounting) -> DayKey {
        switch counting {
        case .calendar: day(containing: use.at)
        case .evening: day(of: use)
        }
    }
}

/// Dart's `String.compareTo`: UTF-16 code units in order.
func utf16Less(_ a: String, _ b: String) -> Bool {
    a.utf16.lexicographicallyPrecedes(b.utf16)
}
