import Foundation
import Testing
import Engine
import Store

@Test func theYearIsInSeasonFromDecemberToMidJanuary() {
    #expect(Year.inSeason(DayKey(year: 2026, month: 12, day: 1)!) == 2026)
    #expect(Year.inSeason(DayKey(year: 2027, month: 1, day: 15)!) == 2026)
    #expect(Year.inSeason(DayKey(year: 2027, month: 1, day: 16)!) == nil)
    #expect(Year.inSeason(DayKey(year: 2026, month: 11, day: 30)!) == nil)
    let cards = Year.cards(2026, journal: insightsJournal(), today: insightsToday)
    #expect(cards.first == .journal(entries: 154, days: 120))
    #expect(cards.count == 2)
}
