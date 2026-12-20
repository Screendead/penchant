import Foundation
import Testing
import Engine
import Store

@Test func aMarkedDateComparesTheFourWeeksEachSide() {
    let j = insightsJournal()
    let marked = Chapters.compare("wine", around: insightsToday.adding(days: -40), journal: j, today: insightsToday)
    #expect(marked.before != nil && marked.after != nil)
    #expect(marked.line == "1.3 a day before. 1.3 a day after.")
    let early = Chapters.compare("wine", around: insightsToday.adding(days: -110), journal: j, today: insightsToday)
    #expect(early.before == nil && early.after != nil)
    let recent = Chapters.compare("wine", around: insightsToday.adding(days: -5), journal: j, today: insightsToday)
    #expect(recent.after == nil && recent.line == "1.3 a day before.")
}
