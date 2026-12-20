import Foundation
import Store

// The year (`insights-and-models.md` section 9): cards computed on the phone, free, no coach.

public enum YearCard: Hashable, Sendable {
    /// A habit's year: its total, the days it was logged on and its busiest month (1 to 12).
    case habit(id: String, total: Double, days: Int, busiestMonth: Int?)
    /// Entries logged over the year, on how many days.
    case journal(entries: Int, days: Int)
}

public enum Year {
    /// The year whose cards are in season on `today`: from 1 December that year to 15 January the next.
    public static func inSeason(_ today: DayKey) -> Int? {
        if today.month == 12 { return today.year }
        if today.month == 1 && today.day <= 15 { return today.year - 1 }
        return nil
    }

    /// The year owner brings the frozen app's cards (`lib/year/` on master) across; this is the totals alone.
    public static func cards(_ year: Int, journal: JournalDays, today: DayKey) -> [YearCard] {
        guard let first = DayKey(year: year, month: 1, day: 1), let last = DayKey(year: year, month: 12, day: 31) else { return [] }
        let end = min(last, today)
        let model = journal.dayModel
        let uses = journal.uses.filter { use in
            let day = model.day(containing: use.at)
            return use.measure > 0 && day >= first && day <= end
        }
        guard !uses.isEmpty else { return [] }
        var cards: [YearCard] = [.journal(entries: uses.count, days: Set(uses.map { model.day(containing: $0.at) }).count)]
        for habit in journal.habits {
            let mine = uses.filter { $0.habitID == habit.id }
            guard !mine.isEmpty else { continue }
            var months = [Double](repeating: 0, count: 12)
            for use in mine { months[model.day(containing: use.at).month - 1] += use.measure }
            let top = months.indices.max { months[$0] < months[$1] || (months[$0] == months[$1] && $0 > $1) }
            cards.append(.habit(
                id: habit.id, total: journal.total(habit.id, from: first, through: end),
                days: Set(mine.map { model.day(containing: $0.at) }).count, busiestMonth: top.map { $0 + 1 }))
        }
        return cards
    }
}
