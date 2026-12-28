import Foundation
import Testing
import Engine
import Store

// A use at 01:00 counts on the date the clock shows, as on Today and as in the older app's Trends: History once moved it to
// the evening before, and said "Today, 0 cups" under a tally of two.

private let zone = TimeZone(identifier: "Europe/London")!
private let model = DayModel(timeZone: zone)
private let today = DayKey(year: 2026, month: 3, day: 20)!
private let yesterday = today.adding(days: -1)

private func at(_ day: DayKey, _ hour: Int) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    return calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: hour))!
}

@Test func aDrinkAfterMidnightCountsOnItsOwnDateInEveryTotal() {
    let uses = [
        HabitUse(habitID: "Wine", at: at(yesterday, 21), measure: 2), HabitUse(habitID: "Wine", at: at(today, 1), measure: 1),
    ]
    let info = HabitInfo(id: "Wine", createdAt: at(today.adding(days: -200), 12), archived: false)
    let habit = FigureHabit(info: info, name: "Wine", category: "alcohol", unitLabel: "glasses", unitSingular: "glass")
    let days = JournalDays(dayModel: model, habits: [info], uses: uses)
    #expect(days.total("Wine", on: yesterday) == 2 && days.total("Wine", from: today, through: today) == 1)

    let book = FigureBook(days: days, habits: [habit], today: today)
    #expect(ChartFigures(ChartSpec(series: [.init(.habit, id: "Wine")], rangeDays: 2), book: book).series[0].values == [2, 1])
    #expect(TrendsFigures.readout(TrendsSelection(habit: "Wine"), bucket: 29, book: book)?.amount == "1 glass")
    #expect(ReportData.make(ReportOptions(habitIDs: ["Wine"]), book: book).habits[0].days.suffix(2).map(\.count) == [2, 1])
    // Patterns still reads one night as one evening.
    #expect(days.lateDayTotal("Wine", on: yesterday) == 3)
}
