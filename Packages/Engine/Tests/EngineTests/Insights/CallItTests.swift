import Foundation
import Testing
import Engine
import Store

@Test func aGuessIsOpenAnyDayOfItsWeekAndEveryGuessIsScored() {
    let monday = DayKey(year: 2026, month: 12, day: 7)!
    #expect(CallIt.open(monday, today: monday) && CallIt.open(monday, today: monday.adding(days: 6)))
    #expect(!CallIt.open(monday, today: monday.adding(days: 7)) && !CallIt.open(monday.adding(days: 1), today: monday.adding(days: 1)))
    #expect(CallIt.valid(low: 8, high: 8) && !CallIt.valid(low: 9, high: 8))
    #expect(CallIt.practice(today: insightsToday).count == 8 && CallIt.practice(today: insightsToday).last == DayKey(year: 2026, month: 12, day: 7))

    let calls = [
        WeekCalls(week: monday, guesses: [CallGuess(habitID: "wine", low: 8, high: 10, madeOn: monday)]),
        WeekCalls(week: monday.adding(days: -7), guesses: [CallGuess(habitID: "wine", low: 4, high: 6, madeOn: monday.adding(days: -3))]),
        WeekCalls(week: monday.adding(days: -14), guesses: [CallGuess(habitID: "coffee", low: 1, high: 2, madeOn: monday.adding(days: -14))]),
        WeekCalls(week: monday.adding(days: 7), guesses: [CallGuess(habitID: "wine", low: 8, high: 10, madeOn: monday.adding(days: 7))]),
    ]
    let score = CallIt.score("wine", calls: calls, journal: insightsJournal(), today: insightsToday)
    #expect(score == CallScore(scored: 2, held: 1, late: 1, lean: nil))
    #expect(CallIt.lineTop("wine", journal: insightsJournal(), today: insightsToday) == 14)
}
