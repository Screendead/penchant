import Foundation
import Testing
import Engine
import Store

// One night must read the same on Trends, a habit's page, the report and the coach's figures: every total there
// counts a use before 05:00 to the evening before, through `DayModel.day(of:counting:)`.

private let zone = TimeZone(identifier: "Europe/London")!
private let model = DayModel(timeZone: zone)
private let today = DayKey(year: 2026, month: 3, day: 20)!

private func at(_ day: DayKey, _ hour: Int) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    return calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: hour))!
}

private let friday = today.adding(days: -1)
/// Two glasses on Friday evening, one at 01:00 on Saturday, and one caught up for Saturday with a guessed 02:00.
private let uses = [
    HabitUse(habitID: "Wine", at: at(friday, 21), measure: 2),
    HabitUse(habitID: "Wine", at: at(today, 1), measure: 1),
    HabitUse(habitID: "Wine", at: at(today, 2), measure: 1, caughtUp: true),
]
private let info = HabitInfo(id: "Wine", createdAt: at(today.adding(days: -200), 12), archived: false)

@Test func aDrinkAfterMidnightCountsToTheEveningBeforeInEveryTotal() {
    let range = UsageRange(today: today, rangeDays: 2, stepDays: 1)
    #expect(Figures(dayModel: model, counting: .evening).bucketTotals(range, uses) == [3, 1])
    #expect(Figures(dayModel: model).bucketTotals(range, uses) == [2, 2])

    let evening = JournalDays(dayModel: model, habits: [info], uses: uses, counting: .evening)
    #expect(evening.total("Wine", on: friday) == 3)
    #expect(evening.total("Wine", from: friday, through: friday) == 3)
    #expect(evening.total("Wine", on: friday) == evening.lateDayTotal("Wine", on: friday))
    let calendar = JournalDays(dayModel: model, habits: [info], uses: uses)
    #expect(calendar.total("Wine", on: friday) == 2)
}

@Test func theBookCountsAsItsDaysDoSoAChartAndItsComparisonAgree() {
    let habit = FigureHabit(info: info, name: "Wine", category: "alcohol", unitLabel: "glasses", unitSingular: "glass")
    let book = FigureBook(
        days: JournalDays(dayModel: model, habits: [info], uses: uses, counting: .evening), habits: [habit], today: today)
    let card = ChartFigures(ChartSpec(series: [.init(.habit, id: "Wine")], rangeDays: 2), book: book)
    #expect(card.series[0].values == [3, 1])
    #expect(card.comparison?.perDay == 2)
    #expect(book.figures.afterMidnight(on: friday, uses) == 1)
}

@Test func theHourProfileStaysOnTheClock() {
    let range = UsageRange(today: today, rangeDays: 2, stepDays: 1)
    let hours = Figures(dayModel: model, counting: .evening).hourProfile(range, uses).hours
    #expect(hours[1] == 1 && hours[2] == 1 && hours[21] == 2)
}
