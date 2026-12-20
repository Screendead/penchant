import Testing
import Engine
import Store

// A report's period rolls back from today in whole weeks: "1 month" once read 1 to 17 December and showed 1 dram,
// not 9. The figures' owner checks `ReportData.make` here against the same functions Trends draws from.

@Test func everyPeriodRollsBackFromTodayInWholeWeeks() {
    let today = DayKey(year: 2026, month: 12, day: 17)!
    #expect(ReportOptions.Period.fourWeeks.start(today: today) == DayKey(year: 2026, month: 11, day: 20)!)
    for period in ReportOptions.Period.allCases {
        #expect(period.days % 7 == 0)
        #expect(period.start(today: today).days(to: today) + 1 == period.days)
    }
    #expect(ReportOptions.Paper(region: "US") == .letter && ReportOptions.Paper(region: "GB") == .a4)
}
