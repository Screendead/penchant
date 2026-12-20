import Foundation
import Testing
import Engine
import Store

private let nodes: [LinkNode] = [
    .sleepAmount, .sleepTiming, .recovery, .movement, .training, .eatingEnergy, .eatingTiming, .caffeine, .alcohol,
    .habit("wine"), .moodPleasantness, .moodEnergy, .weightTrend, .load, .screenTime, .urge,
]

private func link(_ source: LinkNode, _ target: LinkNode, lag: LagWindow?, effect: Double, failed: [LinkCheck] = []) -> Link {
    Link(source: source, target: target, lag: lag, directed: lag != nil, effect: effect, interval: (effect - 9)...(effect + 9),
         falseSignRate: 0.04, grade: failed.isEmpty ? .consistent : nil, failed: failed, rows: 214, heldFixed: .basics)
}

@Test func noFindingOrRefusalWordClaimsACauseOrJudges() {
    var said: [String] = []
    for s in nodes {
        for t in nodes where t.canBeTarget && t != s {
            for lag in LagWindow.allCases.map(Optional.some) + [nil] {
                for effect in [-25.0, 25.0] {
                    let l = link(s, t, lag: lag, effect: effect, failed: [.interval, .days])
                    said += [PatternWords.sentence(l) { _ in "Wine" }, PatternWords.strength(l), PatternWords.why(l)]
                    for (needs, wants) in [(nil, nil), (9, nil), (nil, InsightSource.health), (nil, .calendar)] {
                        said.append(PatternWords.notClear(NotClear(habitID: "wine", link: l, needs: needs, wants: wants)) { _ in "Wine" })
                    }
                }
            }
        }
    }
    said.append(PatternWords.chip)
    for line in said {
        let words = " " + line.lowercased().filter { $0.isLetter || $0 == " " } + " "
        for banned in PatternWords.banned { #expect(!words.contains(" \(banned) "), "\(line)") }
    }
    #expect(PatternWords.sentence(link(.habit("wine"), .sleepAmount, lag: .previousDay, effect: -25)) { _ in "Wine" }
        == "The day after more wine, sleep is about 25 min shorter.")
}

@Test func theKeptReportReadsBackWholeAndAnotherFormatReadsAsAbsent() throws {
    let shown = link(.habit("wine"), .sleepAmount, lag: .previousDay, effect: -25)
    let scored = Link(
        source: .screenTime, target: .moodEnergy, lag: .sameDay, directed: true, effect: -0.4, interval: -0.7...(-0.1),
        falseSignRate: 0.03, grade: .consistent, failed: [], rows: 190, heldFixed: .everyNode, score: -3.9)
    let near = link(.load, .habit("wine"), lag: nil, effect: 0.3, failed: [.days])
    let report = InsightsReport(
        asOf: insightsToday, patterns: [Pattern(id: "a", link: shown, isNew: true), Pattern(id: "b", link: scored, isNew: false)],
        notClear: ["wine": NotClear(habitID: "wine", link: near, needs: 9, wants: .calendar)],
        descriptions: InsightsEngine.report(InsightsInput(today: insightsToday, journal: insightsJournal())).descriptions,
        changes: [Chapter(start: insightsToday.adding(days: -60), end: insightsToday, startRange: insightsToday.adding(days: -64)...insightsToday.adding(days: -58),
                          levels: [.init(series: "wine", value: 1.4)], sure: false)],
        unavailable: [Unavailable(node: .sleepAmount, source: .health, reason: .notConnected)], modelDays: 120)
    let data = try #require(KeptReport.encode(report))
    #expect(KeptReport.decode(data) == report)
    let older = String(decoding: data, as: UTF8.self)
        .replacingOccurrences(of: "\"format\":\(InsightsReport.currentFormat)", with: "\"format\":0")
    #expect(KeptReport.decode(Data(older.utf8)) == nil)
    #expect(KeptReport.decode(Data("{}".utf8)) == nil)
}

@Test func sessionDaysDescribeOnlyAboveTheirFloorAndNeverAsAFinding() {
    let journal = insightsJournal()
    let tuesdays = (0..<90).map { insightsToday.adding(days: -$0) }.filter { $0.weekdayIndex == 1 }
    let few = InsightsInput(today: insightsToday, journal: journal, sessions: tuesdays.prefix(9).map { SessionMoment(day: $0, state: .done) })
    #expect(!few.descriptions("wine").contains { $0.kind == .sessionDays })
    let input = InsightsInput(today: insightsToday, journal: journal, sessions: tuesdays.map { SessionMoment(day: $0, state: .done) })
    let made = input.descriptions("wine").first { $0.kind == .sessionDays }
    #expect(made?.text == "On days with a session: 1 a day. Without one: 1.3 a day. Last 90 days.")
    #expect(InsightsEngine.report(input).patterns == InsightsEngine.report(few).patterns)
}
