import Foundation
import Store

// What changed and when (`insights-and-models.md` section 6): steady stretches across habits, sessions and
// weigh-ins, and the dates the person marked. Chapters claim no cause, carry no p-value and sit outside every
// family. The tested falls and shifts wait for the model.

public struct Chapter: Hashable, Sendable {
    public struct Level: Hashable, Sendable {
        /// A habit's id, or "sessions" or "weight".
        public let series: String
        /// The stretch's average a day (a week for sessions; the level for weight).
        public let value: Double

        public init(series: String, value: Double) {
            self.series = series
            self.value = value
        }
    }

    public let start: DayKey
    /// The last day of the stretch.
    public let end: DayKey
    /// How far the bootstrap moves the start; nil for the first chapter.
    public let startRange: ClosedRange<DayKey>?
    public let levels: [Level]

    public init(start: DayKey, end: DayKey, startRange: ClosedRange<DayKey>? = nil, levels: [Level]) {
        self.start = start
        self.end = end
        self.startRange = startRange
        self.levels = levels
    }
}

/// A habit before and after a marked date, as two numbers and never a verdict.
public struct MarkedComparison: Hashable, Sendable {
    public static let days = 28

    public let habitID: String
    public let day: DayKey
    /// Nil when the journal does not reach 28 days that side.
    public let before: Double?
    public let after: Double?

    /// "1.9 a day before. 1.2 a day after."
    public var line: String? {
        switch (before, after) {
        case let (b?, a?): "\(Comparison.number(b)) a day before. \(Comparison.number(a)) a day after."
        case let (b?, nil): "\(Comparison.number(b)) a day before."
        case let (nil, a?): "\(Comparison.number(a)) a day after."
        case (nil, nil): nil
        }
    }
}

public enum Chapters {
    /// The changes owner ports PELT and its boundary bootstrap (`lib/chapters/chapters_math.dart` on master) against
    /// Dart-made goldens; until then there are no chapters.
    public static func find(_ input: InsightsInput) -> [Chapter] { [] }

    /// The 28 days each side of `day`, the day itself counted as after.
    public static func compare(_ habitID: String, around day: DayKey, journal: JournalDays, today: DayKey) -> MarkedComparison {
        let span = journal.span(of: habitID)
        let n = MarkedComparison.days
        var before: Double?
        var after: Double?
        if let first = span?.lowerBound, first.days(to: day) >= n {
            before = journal.total(habitID, from: day.adding(days: -n), through: day.adding(days: -1)) / Double(n)
        }
        if span != nil, day.days(to: today) >= n - 1 {
            after = journal.total(habitID, from: day, through: day.adding(days: n - 1)) / Double(n)
        }
        return MarkedComparison(habitID: habitID, day: day, before: before, after: after)
    }
}
