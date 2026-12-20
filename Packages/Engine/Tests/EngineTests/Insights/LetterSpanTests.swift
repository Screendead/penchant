import Foundation
import Testing
import Engine
import Store

@Test func aLetterCoversMonthsBackOrThisYear() {
    #expect(LetterSpan.usual(insightsToday) == .thisYear && LetterSpan.usual(DayKey(year: 2026, month: 6, day: 2)!) == .threeMonths)
    #expect(LetterSpan.thisYear.range(today: insightsToday) == DayKey(year: 2026, month: 1, day: 1)!...insightsToday)
    #expect(LetterSpan.year.range(today: insightsToday).lowerBound == DayKey(year: 2025, month: 12, day: 21)!)
    let march31 = DayKey(year: 2026, month: 3, day: 31)!
    #expect(LetterSpan.month.range(today: march31).lowerBound == DayKey(year: 2026, month: 3, day: 1)!)
    #expect(LetterSpan.allCases.map(\.name) == ["1 month", "3 months", "6 months", "12 months", "This year"])
}
