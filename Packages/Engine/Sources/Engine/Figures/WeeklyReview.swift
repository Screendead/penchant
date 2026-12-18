import Foundation
import Store

/// The review of the last whole Monday-to-Sunday week. The frozen app's `buildWeeklyReview`; each habit's totals
/// and usual come from `JournalDays.usual`, the one place a usual is computed.
public struct WeeklyReview: Sendable {
    public struct HabitWeek: Sendable {
        public let id: String
        public let entries: Int
        public let usual: Usual
    }

    public struct HourCount: Hashable, Sendable {
        public let hour: Int
        public let entries: Int
    }

    public struct TriggerCount: Hashable, Sendable {
        public let label: String
        public let entries: Int
    }

    public struct TagCount: Hashable, Sendable {
        public let path: String
        public let entries: Int
    }

    /// [start, end): Monday to the next Monday.
    public let start: DayKey
    public let end: DayKey
    /// Every unarchived habit, and an archived one only with entries in the week, in the habits' order.
    public let habits: [HabitWeek]
    /// The week's entries by local hour.
    public let hours: [Int]
    /// Most entries first; ties by label.
    public let triggers: [TriggerCount]
    /// The tree triggers of `triggers` by path, in the same order.
    public let tags: [TagCount]
    /// How many times the week's entries name a free-text trigger.
    public let ownWords: Int
    /// Per habit id, the days of the week with an entry.
    public let days: [String: Int]

    /// The last whole week before `today`.
    public static func week(before today: DayKey) -> (start: DayKey, end: DayKey) {
        let monday = today.monday
        return (monday.adding(days: -7), monday)
    }

    public init(today: DayKey, journal: JournalDays) {
        let (start, end) = Self.week(before: today)
        let model = journal.dayModel
        var entries: [String: Int] = [:]
        var hours = [Int](repeating: 0, count: 24)
        var triggers: [(String, Int)] = []
        var paths: [(String, Int)] = []
        var days: [String: Set<DayKey>] = [:]
        var ownWords = 0
        func bump(_ list: inout [(String, Int)], _ key: String) {
            if let i = list.firstIndex(where: { $0.0 == key }) { list[i].1 += 1 } else { list.append((key, 1)) }
        }
        for use in journal.uses {
            let day = model.day(containing: use.at)
            guard day >= start, day < end else { continue }
            entries[use.habitID, default: 0] += 1
            hours[model.clockMinutes(of: use.at) / 60] += 1
            days[use.habitID, default: []].insert(day)
            for path in use.triggers {
                let label = TriggerTree.display(path).trimmingCharacters(in: .whitespacesAndNewlines)
                if label.isEmpty { continue }
                bump(&triggers, label)
                if TriggerTree.isFreeText(path) { ownWords += 1 } else { bump(&paths, path) }
            }
        }
        self.start = start
        self.end = end
        self.habits = journal.habits.compactMap { h in
            let n = entries[h.id] ?? 0
            guard !h.archived || n > 0 else { return nil }
            return HabitWeek(id: h.id, entries: n, usual: journal.usual(h.id, weekOf: start))
        }
        self.hours = hours
        self.days = days.mapValues(\.count)
        self.ownWords = ownWords
        self.tags = paths.sorted { a, b in
            a.1 != b.1 ? a.1 > b.1 : utf16Less(TriggerTree.display(a.0), TriggerTree.display(b.0))
        }.map { TagCount(path: $0.0, entries: $0.1) }
        self.triggers = triggers.sorted { a, b in a.1 != b.1 ? a.1 > b.1 : utf16Less(a.0, b.0) }
            .map { TriggerCount(label: $0.0, entries: $0.1) }
    }

    /// The `n` hours with most entries, most first, earlier first on a tie.
    public func busiest(_ n: Int) -> [HourCount] {
        (0..<24).filter { hours[$0] > 0 }
            .sorted { hours[$0] != hours[$1] ? hours[$0] > hours[$1] : $0 < $1 }
            .prefix(n).map { HourCount(hour: $0, entries: hours[$0]) }
    }
}
