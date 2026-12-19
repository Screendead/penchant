import Foundation
import Testing
import Engine
import Store

// Spend, group totals and the chart card have no Dart oracle (Trends draws measureOf alone); these cases are worked
// by hand. The ported functions they call are pinned by 20-figures.json.

private let zone = TimeZone(identifier: "Europe/London")!
private let model = DayModel(timeZone: zone)
private let today = DayKey(year: 2026, month: 3, day: 20)!

private func at(_ day: DayKey, _ hour: Int) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    return calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: hour))!
}

private func habit(_ id: String, _ category: String, price: Double? = nil, unit: String = "glasses") -> FigureHabit {
    FigureHabit(
        info: HabitInfo(id: id, createdAt: at(DayKey(year: 2025, month: 6, day: 1)!, 12), archived: false), name: id,
        category: category, costPerUnit: price, currency: price == nil ? nil : "GBP", unitLabel: unit)
}

private let habits = [habit("Wine", "alcohol", price: 6.5), habit("Beer", "alcohol"), habit("Coffee", "caffeine", unit: "cups")]

/// Wine 2 a day for the last 28 days and 1 a day the 28 before; Beer 1 on each of the last 3 days; Coffee 3 today.
private let book: FigureBook = {
    var uses: [HabitUse] = []
    for back in 0..<56 {
        uses.append(HabitUse(habitID: "Wine", at: at(today.adding(days: -back), 20), measure: back < 28 ? 2 : 1))
    }
    for back in 0..<3 { uses.append(HabitUse(habitID: "Beer", at: at(today.adding(days: -back), 19), measure: 1)) }
    uses.append(HabitUse(habitID: "Coffee", at: at(today, 8), measure: 3))
    return FigureBook(
        days: JournalDays(dayModel: model, habits: habits.map(\.info), uses: uses), habits: habits, today: today)
}()

@Test func spendIsTheMeasureTimesThePriceAndLeavesOutUnpricedHabits() {
    let wine = book.value(.spend, .init(.habit, id: "Wine", measure: .spend), rangeDays: 7, at: at(today, 21))
    #expect(wine == .amount(7 * 2 * 6.5))
    let alcohol = book.value(.spend, .init(.category, id: "alcohol", measure: .spend), rangeDays: 7, at: at(today, 21))
    #expect(alcohol == .amount(7 * 2 * 6.5))
}

@Test func groupTotalsInTheOrderTheirFirstHabitWasMade() {
    let groups = book.value(.groupTotals, .init(.habit, id: "Wine"), rangeDays: 7, at: at(today, 21))
    #expect(groups == .groups([GroupTotal(category: "alcohol", total: 14 + 3), GroupTotal(category: "caffeine", total: 3)]))
}

@Test func theChartCardForTwentyEightDaysAgainstTheFourWeeksBefore() {
    let card = ChartFigures(ChartSpec(series: [.init(.habit, id: "Wine")], rangeDays: 28), book: book)
    #expect(card.label == "Wine, last 28 days")
    #expect(card.figure == "56 glasses")
    #expect(card.comparison?.line == "2 a day. Usually 1.")
    #expect(card.comparison?.band == .wellAbove)
    #expect(card.series.count == 1 && card.series[0].values == [Double](repeating: 2, count: 28))
    #expect(card.starts.first == today.adding(days: -27) && card.stepDays == 1)
}

@Test func aCategorySumsItsHabitsAndAComparedSeriesIsDrawnBeside() {
    let card = ChartFigures(
        ChartSpec(series: [.init(.category, id: "alcohol")], rangeDays: 7, compare: .init(.habit, id: "Coffee")),
        book: book)
    #expect(card.label == "Alcohol, last 7 days")
    #expect(card.figure == "17")
    #expect(card.series.map(\.name) == ["Alcohol", "Coffee"])
    #expect(card.series[0].values == [2, 2, 2, 2, 3, 3, 3])
    #expect(card.series[1].values == [0, 0, 0, 0, 0, 0, 3])
}

@Test func longRangesGoWeeklyAndMoodHasNothingToDrawYet() {
    let long = ChartFigures(ChartSpec(series: [.init(.habit, id: "Wine")], rangeDays: 120), book: book)
    #expect(long.stepDays == 7 && long.starts.count == 17)
    let mood = ChartFigures(ChartSpec(series: [.init(.mood)]), book: book)
    #expect(mood.empty && mood.comparison == nil)
}
