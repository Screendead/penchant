import Foundation
import Store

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
