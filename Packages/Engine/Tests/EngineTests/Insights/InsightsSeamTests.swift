import Foundation
import Testing
import Engine
import Store

@Test func untilTheModelPassesItsGatesTheReportHoldsNoFindingAndNoRefusal() {
    let report = InsightsEngine.report(InsightsInput(today: insightsToday, journal: insightsJournal()))
    #expect(!LinkModel.passedItsGates)
    #expect(report.patterns.isEmpty && report.notClear.isEmpty && report.unavailable.isEmpty)
    #expect(report.format == InsightsReport.currentFormat && report.asOf == insightsToday)
    #expect(report.modelDays == 120)
}

@Test func descriptionsRideTheReportLabelledAndNeverAsPatterns() {
    let report = InsightsEngine.report(InsightsInput(today: insightsToday, journal: insightsJournal()))
    #expect(!report.descriptions(for: "wine").isEmpty)
    #expect(report.patterns(for: "wine").isEmpty)
    #expect(Description.label == "Description, not a finding")
}

@Test func urgesAreNeverATargetAndLateNodesWaitFor180Days() {
    #expect(!LinkNode.urge.canBeTarget && LinkNode.habit("wine").canBeTarget)
    #expect(LinkNode.load.fromDays == 180 && LinkNode.sleepAmount.fromDays == 90)
    #expect(LagWindow.windows(days: 100) == [.sameDay, .previousDay])
    #expect(LagWindow.windows(days: 200).count == 4 && LagWindow.windows(days: 400).count == 6)
}

@Test func theGeneratorRepeats() {
    var a = SplitMix64(seed: 7)
    var b = SplitMix64(seed: 7)
    #expect((0..<5).map { _ in a.next() } == (0..<5).map { _ in b.next() })
    var zero = SplitMix64(seed: 0)
    #expect(zero.next() == 0xE220_A839_7B1D_CDAF)
}

@Test func theStripLineReadsTheModelsOwnThreshold() {
    let progress = ModelProgress(unit: .days, needs: LinkModel.showsFromDays, has: 41)
    #expect(progress.line == "Patterns need 90 days. You have 41.")
    #expect(ModelOutputs().report == nil)
}
