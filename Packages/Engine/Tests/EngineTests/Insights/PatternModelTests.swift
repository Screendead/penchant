import Engine
import Foundation
import InsightsTruth
import Store
import Testing

// The model of what goes with what, on made-up people whose truth is known. The acceptance run over hundreds of
// people is the InsightsTruthRun command; these hold only what would be costly to break unnoticed.

private func person(_ seed: UInt64, days: Int, links: [PlantedLink] = [], change: (inout TruthSpec) -> Void = { _ in }) -> TruthPerson {
    var spec = TruthSpec(days: days, links: links)
    change(&spec)
    return truthPerson(seed: seed, salt: 1, spec)
}

@Test func aStrongLinkOverAYearIsFoundTheRightWayRound() {
    let link = PlantedLink(TruthNode.sleep, TruthNode.energy, .sameDay, 0.8)
    let result = PatternModel.look(person(11, days: 365, links: [link]).input, settings: PatternSettings().with { $0.floorShare = 0 })
    let found = result.shown.first { $0.best.source == .sleep && $0.best.target == .energy }
    #expect(found != nil && found!.size > 0 && found!.best.lag == .sameDay)
    #expect(!result.shown.contains { $0.best.source == .energy && $0.best.target == .sleep })
}

@Test func theUrgeIsNeverATargetAndAMissingSourceDropsItsNode() {
    let without = person(12, days: 120) { $0.hasHealth = false }
    let result = PatternModel.look(without.input)
    #expect(!result.verdicts.contains { $0.best.target == .urge })
    #expect(result.verdicts.contains { $0.best.source == .urge })
    #expect(!result.nodes.contains(.sleep) && !result.nodes.contains(.recovery) && !result.nodes.contains(.movement))
    #expect(result.nodes.contains(.pleasantness))
}

@Test func aHabitIsNeverSetAgainstItsOwnSubstanceWithMeals() {
    let result = PatternModel.look(person(13, days: 120).input)
    #expect(!result.verdicts.contains { ($0.best.source == .habit("wine") && $0.best.target == .alcohol) || ($0.best.source == .alcohol && $0.best.target == .habit("wine")) })
    #expect(!result.verdicts.contains { ($0.best.source == .habit("coffee") && $0.best.target == .caffeine) || ($0.best.source == .caffeine && $0.best.target == .habit("coffee")) })
}

@Test func underSixWeeksTheReportSaysOnlyThatItIsLearning() {
    let report = InsightsEngine.report(person(14, days: 30, links: TruthLinks.wide).input)
    #expect(report.learning?.days == 30 && report.patterns.isEmpty && report.notClear.isEmpty)
}

@Test func beforeNinetyDaysNothingIsAFinding() {
    let link = PlantedLink(TruthNode.sleep, TruthNode.energy, .sameDay, 0.8)
    let report = InsightsEngine.report(person(15, days: 60, links: [link]).input)
    #expect(report.learning == nil && !report.patterns.contains { $0.grade != .early })
    #expect(report.patterns.allSatisfy { $0.size == nil && $0.figures == nil })
}

// One look, not the steadied seven: the steadying is the same look on fewer days.
@Test func theSameDaysGiveTheSamePatternsAndTheySurviveBeingKept() throws {
    let input = person(16, days: 365, links: TruthLinks.wide).input
    let once = PatternSettings().with { $0.steadyLooks = 1 }
    let found = Patterns.find(input, settings: once)
    #expect(found.patterns == Patterns.find(input, settings: once).patterns)
    #expect(!found.patterns.isEmpty)
    let report = InsightsReport(asOf: input.today, patterns: found.patterns, notClear: found.notClear)
    let kept = try #require(KeptReport.encode(report))
    #expect(KeptReport.decode(kept) == report)
}

@Test func aPairIsShownOnlyOnceItHasHeldForThreeWeeks() {
    let link = PlantedLink(TruthNode.sleep, TruthNode.energy, .sameDay, 0.8)
    let input = person(17, days: 120, links: [link]).input
    let open = PatternSettings().with { $0.floorShare = 0 }
    let pair: (PairVerdict) -> Bool = { $0.best.source == .sleep && $0.best.target == .energy }
    let looks = [0, 7, 14].map { PatternModel.look(input.earlier(days: $0), settings: open).shown.contains(where: pair) }
    #expect(looks.allSatisfy { $0 })
    #expect(PatternModel.run(input, settings: open).shown.contains(where: pair))
    // At 100 days the third look back has under 90 days, so nothing has held long enough yet.
    #expect(PatternModel.run(input.earlier(days: 20), settings: open).shown.isEmpty)
}
