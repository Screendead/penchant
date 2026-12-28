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

/// Which weeks were carded, opened and skipped: kept sealed on the phone, so a card raised once is never raised
/// again by a relaunch and a skipped week still says so when opened from Look back.
public struct WeekState: Codable, Hashable, Sendable {
    /// The latest week whose card was built.
    public var lastBuilt: DayKey?
    public var opened: Set<DayKey>
    /// Weeks that finished without an open before the next one did.
    public var skipped: Set<DayKey>
    /// The coach's words on a week, so a card opened again sends nothing.
    public var words: [DayKey: String]

    public init(lastBuilt: DayKey? = nil, opened: Set<DayKey> = [], skipped: Set<DayKey> = [], words: [DayKey: String] = [:]) {
        self.lastBuilt = lastBuilt
        self.opened = opened
        self.skipped = skipped
        self.words = words
    }

    /// The week whose card waits on the strip.
    public var waiting: DayKey? { lastBuilt.flatMap { opened.contains($0) ? nil : $0 } }

    /// Takes in what an open at `now` builds; true when anything changed.
    @discardableResult
    public mutating func open(at now: Date, days: DayModel) -> Bool {
        let open = WeekWindow.open(at: now, days: days, lastBuilt: lastBuilt)
        guard let week = open.build else { return false }
        lastBuilt = week
        skipped.formUnion(open.skipped)
        // Kept small: a week older than a year is no longer listed anywhere.
        let floor = week.adding(days: -7 * 53)
        opened = opened.filter { $0 >= floor }
        skipped = skipped.filter { $0 >= floor }
        words = words.filter { $0.key >= floor }
        return true
    }

    private enum Key: String, CodingKey { case lastBuilt, opened, skipped, words }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        func days(_ key: Key) throws -> Set<DayKey> {
            Set(try c.decodeIfPresent([String].self, forKey: key)?.compactMap(DayKey.init(parsing:)) ?? [])
        }
        lastBuilt = try c.decodeIfPresent(String.self, forKey: .lastBuilt).flatMap(DayKey.init(parsing:))
        opened = try days(.opened)
        skipped = try days(.skipped)
        words = Dictionary(
            (try c.decodeIfPresent([String: String].self, forKey: .words) ?? [:]).compactMap { k, v in DayKey(parsing: k).map { ($0, v) } },
            uniquingKeysWith: { a, _ in a })
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        try c.encodeIfPresent(lastBuilt?.text, forKey: .lastBuilt)
        try c.encode(opened.sorted().map(\.text), forKey: .opened)
        try c.encode(skipped.sorted().map(\.text), forKey: .skipped)
        try c.encode(Dictionary(uniqueKeysWithValues: words.map { ($0.key.text, $0.value) }), forKey: .words)
    }
}

public struct WeeklyCard: Hashable, Sendable {
    public struct HabitLine: Hashable, Sendable {
        public let habitID: String
        public let total: Double
        /// The mean of the four weeks before; nil without them.
        public let usual: Double?
        /// The four weeks before and this one, oldest first.
        public let weeks: [Double]
        public let comparison: Comparison
        public let urges: UrgeCount?
        /// The week's entries.
        public let entries: Int
        /// What was going on, most named first: this habit's entries only.
        public let triggers: [WeeklyReview.TriggerCount]
    }

    /// A mood word and how many of the week's logs named it.
    public struct MoodCount: Hashable, Sendable {
        public let word: String
        public let logs: Int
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

        /// The week's sessions from the training record: planned are those not excused, done those kept, partly
        /// done or made up; the run is the weeks kept in a row ending with this one. Nil for a week with no session.
        public init?(statuses: [(entry: LedgerEntry, status: EntryStatus)], keptWeeks: [DayKey], week: DayKey) {
            let mine = statuses.filter { DayKey(parsing: $0.entry.ref.day)?.monday == week && $0.status != .excused }
            guard !mine.isEmpty else { return nil }
            let done = mine.count { [.kept, .partial, .madeUp].contains($0.status) }
            let kept = Set(keptWeeks)
            var run = 0
            var monday = week
            while kept.contains(monday) {
                run += 1
                monday = monday.adding(days: -7)
            }
            self.init(done: done, planned: mine.count, weeksInARow: run)
        }
    }

    /// The week's Monday.
    public let week: DayKey
    /// The habit with the most entries that week; nil in a week with none.
    public let headline: HabitLine?
    public let others: [HabitLine]
    public let training: Training?
    /// The headline habit's totals for the six weeks before and this one, oldest first; empty without a headline.
    public let weeks: [Double]
    /// The week's three busiest hours, every habit together.
    public let busiest: [WeeklyReview.HourCount]
    /// The mood words of the week's logs, most first, then by word.
    public let moods: [MoodCount]
    /// The week finished with no open before the next one did, so it got no grade.
    public let skipped: Bool

    /// From the journal as of the end of the week. `moodWords`: one word per feeling named in the week's mood logs.
    public init(
        week: DayKey, journal: JournalDays, urges: [UrgeMoment] = [], moodWords: [String] = [], training: Training? = nil,
        skipped: Bool = false
    ) {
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
            let triggers: [WeeklyReview.TriggerCount] = Self.triggers(h.id, week: week, journal: journal)
            lines.append(
                HabitLine(
                    habitID: h.id, total: h.usual.total, usual: h.usual.value, weeks: h.usual.weeks, comparison: comparison, urges: count,
                    entries: h.entries, triggers: triggers))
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
        self.weeks = headline.map { line in
            (0..<7).map { n -> Double in
                let monday = week.adding(days: -7 * (6 - n))
                return journal.total(line.habitID, from: monday, through: monday.adding(days: 6))
            }
        } ?? []
        self.busiest = review.busiest(3)
        var counts: [String: Int] = [:]
        for word in moodWords { counts[word, default: 0] += 1 }
        self.moods = counts.map { MoodCount(word: $0.key, logs: $0.value) }
            .sorted { $0.logs != $1.logs ? $0.logs > $1.logs : $0.word < $1.word }
        self.skipped = skipped
    }

    /// One habit's triggers in the week, counted as `WeeklyReview` counts every habit's.
    static func triggers(_ habit: String, week: DayKey, journal: JournalDays) -> [WeeklyReview.TriggerCount] {
        let one = JournalDays(
            dayModel: journal.dayModel, habits: journal.habits.filter { $0.id == habit }, uses: journal.uses(of: habit),
            counting: journal.counting)
        return WeeklyReview(today: week.adding(days: 7), journal: one).triggers
    }
}
