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
    #expect(score.scored == 2 && score.held == 1 && score.late == 1 && score.lean == nil)
    #expect(CallIt.lineTop("wine", journal: insightsJournal(), today: insightsToday) == 14)
}

// Printed by master's stats.dart with scoreCalls' interval arithmetic, the middle taken as (low + high) / 2.
@Test func theLeanMatchesMastersScoreCalls() {
    for (df, t) in [(3, 3.1824463052837055), (4, 2.7764451051977934), (7, 2.3646242515927822), (11, 2.2009851600916397), (25, 2.0595385527532954)] {
        #expect(abs(CallIt.tQuantile975(df) - t) < 1e-9)
    }
    let golden: [(weeks: [[Int]], held: Int, mean: Double, lean: CallScore.Lean?, leaning: Int)] = [
        ([[8, 10, 11], [8, 10, 12], [6, 8, 9], [9, 11, 13]], 0, 2.5, .low, 4),
        ([[8, 10, 11], [8, 10, 9], [6, 8, 7], [9, 11, 10]], 3, 0.5, nil, 0),
        ([[8, 10, 6], [8, 10, 7], [6, 8, 5], [9, 11, 8], [5, 7, 7]], 1, -1.6, nil, 0),
        ([[8, 10, 11], [8, 10, 12], [6, 8, 9]], 0, 2.3333333333333335, nil, 0),
        ([[8, 10, 6], [8, 10, 7], [6, 8, 5], [9, 11, 8]], 0, -2.25, .high, 4),
        ([[0, 2, 3], [1, 3, 4], [2, 2, 3], [1, 4, 5], [3, 5, 4], [2, 6, 7]], 1, 1.75, .low, 5),
    ]
    for g in golden {
        let score = CallIt.score(g.weeks.map { ScoredCall(low: $0[0], high: $0[1], total: Double($0[2])) })
        #expect(score.scored == g.weeks.count && score.held == g.held && score.lean == g.lean && score.leaningWeeks == g.leaning)
        #expect(abs(score.meanError - g.mean) < 1e-12)
    }
}

@Test func theHandlesNeverCrossAndTheBandStopsAtEitherEnd() {
    let range = CallRange(low: 8, high: 10, top: 20)
    #expect(range.value(at: 0.42) == 8 && range.value(at: -1) == 0 && range.value(at: 2) == 20)
    #expect(range.moving(.low, to: 14) == CallRange(low: 10, high: 10, top: 20))
    #expect(range.moving(.high, to: 3) == CallRange(low: 8, high: 8, top: 20))
    #expect(range.moving(.high, to: 40).high == 20)
    #expect(range.sliding(by: 5) == CallRange(low: 13, high: 15, top: 20))
    #expect(range.sliding(by: 50) == CallRange(low: 18, high: 20, top: 20))
    #expect(range.sliding(by: -50) == CallRange(low: 0, high: 2, top: 20))
    #expect(range.end(for: 7) == .low && range.end(for: 9) == .low && range.end(for: 12) == .high)
    let one = CallRange(low: 9, high: 9, top: 20)
    #expect(one.end(for: 9) == nil && one.end(for: 8) == .low && one.end(for: 11) == .high)
}

@Test func theLeanIsReadFromTheBestGuess() {
    // The older app's error is the week less the guess, not less the range's middle.
    let scored = ScoredCall(low: 8, high: 14, best: 9, total: 11)
    #expect(scored.held && scored.error == 2)
    let range = CallRange(low: 8, high: 14, mid: 9, top: 20)
    #expect(range.moving(.low, to: 10).mid == 10 && range.moving(.high, to: 8).mid == 8)
    #expect(range.moving(.mid, to: 20).mid == 14 && range.sliding(by: 3).mid == 12)
}
