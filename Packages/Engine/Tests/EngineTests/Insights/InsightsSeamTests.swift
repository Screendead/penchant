import Foundation
import Testing
import Engine
import Store

@Test func theReportDescribesEachHabitInUse() {
    let report = InsightsEngine.report(InsightsInput(today: insightsToday, journal: insightsJournal()))
    #expect(report.format == InsightsReport.currentFormat && report.asOf == insightsToday)
    #expect(!report.descriptions(for: "wine").isEmpty)
}

@Test func theGeneratorRepeats() {
    var a = SplitMix64(seed: 7)
    var b = SplitMix64(seed: 7)
    #expect((0..<5).map { _ in a.next() } == (0..<5).map { _ in b.next() })
    var zero = SplitMix64(seed: 0)
    #expect(zero.next() == 0xE220_A839_7B1D_CDAF)
}

@Test func theKeptReportReadsBackWholeAndAnotherFormatReadsAsAbsent() throws {
    let report = InsightsReport(
        asOf: insightsToday,
        descriptions: InsightsEngine.report(InsightsInput(today: insightsToday, journal: insightsJournal())).descriptions,
        changes: [Chapter(start: insightsToday.adding(days: -60), end: insightsToday, startRange: insightsToday.adding(days: -64)...insightsToday.adding(days: -58),
                          levels: [.init(series: "wine", value: 1.4)], sure: false)])
    let data = try #require(KeptReport.encode(report))
    #expect(KeptReport.decode(data) == report)
    // The last format held findings; its file is made again, not half read.
    let older = String(decoding: data, as: UTF8.self)
        .replacingOccurrences(of: "\"format\":\(InsightsReport.currentFormat)", with: "\"format\":3")
    #expect(KeptReport.decode(Data(older.utf8)) == nil)
    #expect(KeptReport.decode(Data("{}".utf8)) == nil)
}

@Test func sessionDaysDescribeOnlyAboveTheirFloor() {
    let journal = insightsJournal()
    let tuesdays = (0..<90).map { insightsToday.adding(days: -$0) }.filter { $0.weekdayIndex == 1 }
    let few = InsightsInput(today: insightsToday, journal: journal, sessions: tuesdays.prefix(9).map { SessionMoment(day: $0, state: .done) })
    #expect(!few.descriptions("wine").contains { $0.kind == .sessionDays })
    let input = InsightsInput(today: insightsToday, journal: journal, sessions: tuesdays.map { SessionMoment(day: $0, state: .done) })
    let made = input.descriptions("wine").first { $0.kind == .sessionDays }
    #expect(made?.text == "On days with a session: 1 a day. Without one: 1.3 a day. Last 90 days.")
}
