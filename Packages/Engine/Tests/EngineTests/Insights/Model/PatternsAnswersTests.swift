import Foundation
import Testing
@testable import Engine
import EngineTruth
import Store

private func ladder(_ input: InsightsInput, days: Int) -> [ScreenLadderDay] {
    let steps = [15, 30, 60, 0, 90, 120, 30]
    return (0..<days).map { ScreenLadderDay(day: input.today.adding(days: -$0), minutes: steps[$0 % steps.count]) }
}

private func person(days: Int, screenDays: Int) -> InsightsInput {
    var input = Truth.person(seed: 42, TruthSpec(days: days, links: Truth.ci)).input
    input.screen = ladder(input, days: screenDays)
    return input
}

@Test func whileTheModelHasNotPassedNothingOfItReachesPatternsOrTodayWithTheOtherSwitchesOn() {
    let input = person(days: 120, screenDays: 120)
    let open = ModelGates(passed: true, showsNotClear: true, comparesScreenTime: true)
    let shut = ModelGates(passed: false, showsNotClear: true, comparesScreenTime: true)

    // With every switch on the model has something to say, so the shut report below is not empty by accident.
    let opened = InsightsEngine.report(input, gates: open)
    let links = LinkModel.run(input, gates: open).links
    #expect(!links.isEmpty && links.contains { $0.source == .screenTime })
    #expect(!opened.patterns.isEmpty || !opened.notClear.isEmpty)
    #expect(!opened.unavailable.isEmpty)

    let report = InsightsEngine.report(input, gates: shut)
    #expect(LinkModel.run(input, gates: shut) == ModelRun(links: [], days: 120))
    #expect(report.patterns.isEmpty && report.notClear.isEmpty && report.unavailable.isEmpty)
    #expect(report == InsightsEngine.report(input))
    #expect(report == InsightsEngine.report(input, gates: ModelGates(passed: false, showsNotClear: false, comparesScreenTime: false)))
    #expect(ModelGates.shipped == ModelGates(passed: false, showsNotClear: false, comparesScreenTime: false))
}

private func refusal(_ failed: [LinkCheck], needs: Int? = nil, wants: InsightSource? = nil, habitFirst: Bool = true) -> String {
    let (source, target): (LinkNode, LinkNode) = habitFirst ? (.habit("wine"), .sleepAmount) : (.sleepAmount, .habit("wine"))
    let link = Link(source: source, target: target, lag: .previousDay, directed: true, effect: -6, interval: -20...8,
                    falseSignRate: 0.3, grade: nil, failed: failed, rows: 61, heldFixed: .basics)
    return PatternWords.notClear(NotClear(habitID: "wine", link: link, needs: needs, wants: wants)) { _ in "Wine" }
}

@Test func theNotClearLineNamesTheClosestPairAndTheCheckItFailed() {
    #expect(refusal([], needs: 29) == "Wine and sleep came closest. Not enough days yet: 29 more.")
    #expect(refusal([.floor], needs: 1) == "Wine and sleep came closest. Not enough days yet: 1 more.")
    #expect(refusal([.days]) == "Wine and sleep came closest. Not enough days with both yet.")
    #expect(refusal([.floor, .falseSignRate]) == "Wine and sleep came closest. It could still be chance.")
    #expect(refusal([.weeks, .interval]) == "Wine and sleep came closest. The difference could be nothing.")
    #expect(refusal([.floor, .weeks]) == "Wine and sleep came closest. It does not hold every week.")
    #expect(refusal([.floor]) == "Wine and sleep came closest. The difference is small.")
    #expect(refusal([.floor], habitFirst: false) == "Wine and sleep came closest. The difference is small.")
    #expect(refusal([.days], wants: .health) == "Wine and sleep came closest. This needs sleep from Apple Health.")
}

@Test func theDaysStillNeededComeOnlyWhileTheModelIsShortOfThem() {
    let young = Truth.person(seed: 42, TruthSpec(days: 60, links: Truth.ci)).input
    let lines = InsightsEngine.notClear(LinkModel.fit(young), input: young, shown: [])
    #expect(!lines.isEmpty && lines.values.allSatisfy { $0.needs == 30 && $0.reason == .days })
    let grown = Truth.person(seed: 42, TruthSpec(days: 120, links: Truth.ci)).input
    let later = InsightsEngine.notClear(LinkModel.fit(grown), input: grown, shown: [])
    #expect(later.values.allSatisfy { $0.needs == nil })
}

@Test func screenTimeJoinsOnce90DaysHoldALadderStepWhileBusyTimeWaitsFor180() {
    #expect(!ModelTable(person(days: 200, screenDays: 89), screenTime: true).nodes.contains(.screenTime))
    #expect(!ModelTable(person(days: 200, screenDays: 60), screenTime: true).nodes.contains(.screenTime))
    #expect(ModelTable(person(days: 120, screenDays: 90), screenTime: true).nodes.contains(.screenTime))
    #expect(!ModelTable(person(days: 120, screenDays: 120), screenTime: false).nodes.contains(.screenTime))
    #expect(!ModelTable(person(days: 120, screenDays: 120)).nodes.contains(.screenTime))
    // A day recorded as no step counts as a day of data; days after today do not.
    var future = person(days: 120, screenDays: 89)
    future.screen! += [ScreenLadderDay(day: future.today.adding(days: 1), minutes: 30)]
    #expect(!ModelTable(future, screenTime: true).nodes.contains(.screenTime))

    var busy = person(days: 120, screenDays: 120)
    busy.calendar = (0..<120).map {
        CalendarDay(day: busy.today.adding(days: -$0), busyMinutes: 60 * ($0 % 5), eveningBusyMinutes: 0, events: $0 % 5, people: 0)
    }
    let nodes = ModelTable(busy, screenTime: true).nodes
    #expect(nodes.contains(.screenTime) && !nodes.contains(.load))
}
