import Foundation
import Store

// Call it (`insights-and-models.md` section 8): a range guessed for a habit's week, scored on the day model's
// totals, the same ones the weekly card shows.

public struct CallScore: Hashable, Sendable {
    public enum Lean: String, Hashable, Sendable { case high, low }

    /// Weeks with a guess and a finished total.
    public let scored: Int
    /// Ranges that held the week's total.
    public let held: Int
    /// Guesses made after Wednesday: counted, and said.
    public let late: Int
    /// From 4 scored weeks, when the 95% t interval of the mean error excludes zero.
    public let lean: Lean?

    public init(scored: Int, held: Int, late: Int, lean: Lean?) {
        self.scored = scored
        self.held = held
        self.late = late
        self.lean = lean
    }
}

public enum CallIt {
    public static let practiceWeeks = 8
    public static let leanFromWeeks = 4

    /// A guess can be made or changed any day of its week, and not after.
    public static func open(_ week: DayKey, today: DayKey) -> Bool {
        week == week.monday && today >= week && today <= week.adding(days: 6)
    }

    /// Whole units, low no higher than high.
    public static func valid(low: Int, high: Int) -> Bool { low >= 0 && high >= low }

    /// The finished weeks the practice round asks about, oldest first, their totals hidden until guessed.
    public static func practice(today: DayKey) -> [DayKey] {
        (1...practiceWeeks).reversed().map { today.monday.adding(days: -7 * $0) }
    }

    /// The top of the range line: well past the busiest of the last 26 finished weeks, and never under 10.
    public static func lineTop(_ habitID: String, journal: JournalDays, today: DayKey) -> Int {
        let weeks = (1...26).map { n -> Double in
            let monday = today.monday.adding(days: -7 * n)
            return journal.total(habitID, from: monday, through: monday.adding(days: 6))
        }
        return max(10, Int(((weeks.max() ?? 0) * 1.5).rounded(.up)))
    }

    public static func total(_ habitID: String, week: DayKey, journal: JournalDays) -> Double {
        journal.total(habitID, from: week, through: week.adding(days: 6))
    }

    /// Every finished week with a guess for the habit; a week with none is skipped, never a miss. The lean is the
    /// Call it owner's, against the Dart-made golden of `scoreCalls`.
    public static func score(_ habitID: String, calls: [WeekCalls], journal: JournalDays, today: DayKey) -> CallScore {
        var scored = 0
        var held = 0
        var late = 0
        for week in calls {
            guard let monday = DayKey(parsing: week.week), monday.adding(days: 6) < today,
                  let guess = week.guesses.first(where: { $0.habitID == habitID })
            else { continue }
            let total = total(habitID, week: monday, journal: journal)
            scored += 1
            if Double(guess.low) <= total && total <= Double(guess.high) { held += 1 }
            if let made = DayKey(parsing: guess.madeOn), monday.days(to: made) > 2 { late += 1 }
        }
        return CallScore(scored: scored, held: held, late: late, lean: nil)
    }
}
