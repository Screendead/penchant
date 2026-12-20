import Foundation
import Store

// The year (`insights-and-models.md` section 9): cards computed on the phone, free, no coach; and the Letter's
// spans, which the year adds to.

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

/// The period a letter covers (`coach-brain.md` 5.2): 1, 3, 6 or 12 months back from today, or this year.
public enum LetterSpan: Hashable, Sendable, CaseIterable {
    case month, threeMonths, sixMonths, year, thisYear

    public var name: String {
        switch self {
        case .month: "1 month"
        case .threeMonths: "3 months"
        case .sixMonths: "6 months"
        case .year: "12 months"
        case .thisYear: "This year"
        }
    }

    /// "This year" in December and January, else three months.
    public static func usual(_ today: DayKey) -> LetterSpan { today.month == 12 || today.month == 1 ? .thisYear : .threeMonths }

    public func range(today: DayKey, calendar: Calendar = Calendar(identifier: .gregorian)) -> ClosedRange<DayKey> {
        let months: Int
        switch self {
        case .thisYear: return DayKey(year: today.year, month: 1, day: 1)!...today
        case .month: months = 1
        case .threeMonths: months = 3
        case .sixMonths: months = 6
        case .year: months = 12
        }
        var total = today.year * 12 + (today.month - 1) - months
        let year = total / 12
        total -= year * 12
        var day = today.day
        while DayKey(year: year, month: total + 1, day: day) == nil { day -= 1 }
        return DayKey(year: year, month: total + 1, day: day)!.adding(days: 1)...today
    }
}
