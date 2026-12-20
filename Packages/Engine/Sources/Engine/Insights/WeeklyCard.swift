import Foundation
import Store

// The weekly card (`insights-and-models.md` section 7): one per finished Monday-to-Sunday week, computed on the
// phone, whole without the coach. Its windows wait for the next open, so no week is lost to a closed app.

/// "4 urges this week, 3 passed". Urges never join a total.
public struct UrgeCount: Hashable, Sendable {
    public let total: Int
    public let passed: Int

    public init(total: Int, passed: Int) {
        self.total = total
        self.passed = passed
    }

    public init(_ urges: [UrgeMoment]) {
        self.init(total: urges.count, passed: urges.count { $0.outcome == .passed })
    }

    public var line: String? {
        guard total > 0 else { return nil }
        return "\(total) \(total == 1 ? "urge" : "urges") this week, \(passed) passed"
    }
}

public enum WeekWindow {
    /// The local hour on Sunday from which the week's card may be built.
    public static let readyHour = 17

    /// The Monday of the latest week whose card may be built at `now`: this week from Sunday 17:00, else the week
    /// before. Read in the zone the phone is in at the open, so a moved clock never builds a week twice: the caller
    /// keeps the weeks already built.
    public static func latestReady(at now: Date, days: DayModel) -> DayKey {
        let today = days.day(containing: now)
        let monday = today.monday
        let sunday = today.weekdayIndex == 6
        return sunday && days.clockMinutes(of: now) >= readyHour * 60 ? monday : monday.adding(days: -7)
    }

    /// What the first open does. A week is carded and graded once; an open more than a week late grades only the
    /// latest finished week, and the skipped ones say "no grade: the app was not opened that week".
    public struct Open: Hashable, Sendable {
        /// The week whose card goes on the strip; nil when it is already built.
        public let build: DayKey?
        /// Finished weeks since the last one built that never got a card's open.
        public let skipped: [DayKey]
    }

    public static func open(at now: Date, days: DayModel, lastBuilt: DayKey?) -> Open {
        let ready = latestReady(at: now, days: days)
        guard let lastBuilt else { return Open(build: ready, skipped: []) }
        guard ready > lastBuilt else { return Open(build: nil, skipped: []) }
        var skipped: [DayKey] = []
        var week = lastBuilt.adding(days: 7)
        while week < ready {
            skipped.append(week)
            week = week.adding(days: 7)
        }
        return Open(build: ready, skipped: skipped)
    }
}

public struct WeeklyCard: Hashable, Sendable {
    public struct HabitLine: Hashable, Sendable {
        public let habitID: String
        public let total: Double
        /// The mean of the four weeks before; nil without them.
        public let usual: Double?
        public let comparison: Comparison
        public let urges: UrgeCount?
    }

    public struct Training: Hashable, Sendable {
        public let done: Int
        public let planned: Int
        public let weeksInARow: Int

        public init(done: Int, planned: Int, weeksInARow: Int) {
            self.done = done
            self.planned = planned
            self.weeksInARow = weeksInARow
        }

        public var owed: Int { max(0, planned - done) }
    }

    /// The week's Monday.
    public let week: DayKey
    /// The habit with the most entries that week; nil in a week with none.
    public let headline: HabitLine?
    public let others: [HabitLine]
    public let training: Training?
    /// Patterns new or no longer clear that week; empty until the model has passed its gates.
    public let patterns: [Pattern]

    /// From the journal as of the end of the week.
    public init(week: DayKey, journal: JournalDays, urges: [UrgeMoment] = [], training: Training? = nil, patterns: [Pattern] = []) {
        let end = week.adding(days: 6)
        let review = WeeklyReview(today: week.adding(days: 7), journal: journal)
        let model = journal.dayModel
        var lines: [HabitLine] = []
        var entries: [Int] = []
        for h in review.habits {
            let mine: [UrgeMoment] = urges.filter { u in
                let day = model.day(containing: u.at)
                return u.habitID == h.id && day >= week && day <= end
            }
            let comparison: Comparison = journal.plainComparison(h.id, span: week...end)
            let count: UrgeCount? = mine.isEmpty ? nil : UrgeCount(mine)
            lines.append(HabitLine(habitID: h.id, total: h.usual.total, usual: h.usual.value, comparison: comparison, urges: count))
            entries.append(h.entries)
        }
        // The most entries; the earlier habit on a tie.
        var top: Int?
        for i in lines.indices where entries[i] > 0 {
            if let t = top, entries[t] >= entries[i] { continue }
            top = i
        }
        self.week = week
        self.headline = top.map { lines[$0] }
        self.others = lines.indices.filter { $0 != top }.map { lines[$0] }
        self.training = training
        self.patterns = patterns
    }
}
