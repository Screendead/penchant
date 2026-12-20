import Foundation
import Testing
@testable import Engine
import EngineTruth
import Store

// The model's arithmetic, and the rules a reader could never see broken: nothing leaves `run` before the gates,
// a run repeats, urges are never a target, an unknown day is never a zero.

@Test func choleskySolvesAndRefusesWhatIsNotPositiveDefinite() {
    var a: [Double] = [4, 2, 0.6, 2, 5, 1, 0.6, 1, 3]
    #expect(Algebra.factor(&a, n: 3))
    var b: [Double] = [1, 2, 3]
    Algebra.solve(a, n: 3, &b)
    let back = [4 * b[0] + 2 * b[1] + 0.6 * b[2], 2 * b[0] + 5 * b[1] + b[2], 0.6 * b[0] + b[1] + 3 * b[2]]
    for (got, want) in zip(back, [1.0, 2, 3]) { #expect(abs(got - want) < 1e-12) }
    var flat: [Double] = [1, 1, 1, 1]
    #expect(!Algebra.factor(&flat, n: 2))
}

@Test func theNormalScaleAgreesWithItsTables() {
    #expect(abs(Algebra.normalCDF(1.959964) - 0.975) < 1e-6)
    #expect(abs(Algebra.normalQuantile(0.975) - 1.959964) < 1e-6)
    #expect(abs(Algebra.normalQuantile(1e-6) + 4.753424) < 1e-5)
    // t = 2.228 at 10 degrees of freedom is the two-sided 5% point.
    #expect(abs(Algebra.twoSidedP(z: Algebra.score(t: 2.228, df: 10)) - 0.05) < 0.002)
    #expect(Algebra.score(t: -3, df: 200) < 0)
}

@Test func shrinkageShowsNothingInNoiseAndKeepsAClearScore() {
    var r = SplitMix64(seed: 11)
    let noise = (0..<160).map { _ in r.normal() }
    #expect(Shrinkage.falseSignRates(noise).allSatisfy { $0 > LinkModel.falseSignLine })
    let withLinks = noise + [6, -6.5, 7, 5.5, -6, 6.2, 5.8, -7.5]
    let rates = Shrinkage.falseSignRates(withLinks)
    #expect(rates.suffix(8).allSatisfy { $0 < LinkModel.falseSignLine })
    #expect(rates.prefix(160).filter { $0 < LinkModel.falseSignLine }.count <= 1)
    #expect(rates.allSatisfy { $0 >= 0 && $0 <= 1 })
}

@Test func aSlopeIsRecoveredWithWhatIsHeldFixedTakenOut() {
    // y follows yesterday's x at 0.5 a standard deviation, and its own weekday.
    var r = SplitMix64(seed: 5)
    let span = 300
    let days = (0..<span).map { DayKey(year: 2026, month: 1, day: 5)!.adding(days: $0) }
    var x = [Double](repeating: 0, count: span)
    var y = [Double](repeating: 0, count: span)
    for d in 0..<span {
        x[d] = r.normal()
        y[d] = (d > 0 ? 0.5 * x[d - 1] : 0) + (days[d].weekdayIndex == 5 ? 2 : 0) + r.normal()
    }
    let nodes = [Standardised(x, amount: false), Standardised(y, amount: false)]
    let frame = TargetFrame(target: 1, nodes: nodes, habits: [], days: days, planChanges: [], everyNode: false)
    let fit = frame.fit(source: 0, window: .previousDay)!
    let want = 0.5 / Algebra.spread(y)
    #expect(abs(fit.beta - want) < 3 * fit.se)
    #expect(fit.score > 5)
    // The same day's x says nothing about y.
    #expect(abs(frame.fit(source: 0, window: .sameDay)!.score) < 3)
    // The other way round there is nothing: tomorrow's y does not move today's x.
    let back = TargetFrame(target: 0, nodes: nodes, habits: [], days: days, planChanges: [], everyNode: false)
    #expect(abs(back.fit(source: 1, window: .previousDay)!.score) < 3)
    #expect(TargetFrame.window([1, .nan, 3, 5], .threeDays, at: 3) == 2)
    #expect(TargetFrame.window([.nan, .nan], .week, at: 1).isNaN)
}

@Test func theFitRepeatsJudgesEveryPairAndNeverTargetsAnUrge() {
    let person = Truth.person(seed: 42, TruthSpec(days: 120, links: Truth.ci))
    let first = LinkModel.fit(person.input)
    #expect(first == LinkModel.fit(person.input))
    #expect(first.days == 120 && !first.abandoned)
    let nodes = ModelTable(person.input).nodes
    #expect(nodes.contains(.urge) && !nodes.contains(.sleepTiming) && !nodes.contains(.load) && !nodes.contains(.screenTime))
    #expect(first.links.count == nodes.count * (nodes.count - 1) - (nodes.count - 1))
    #expect(first.links.allSatisfy { $0.target != .urge && $0.grade != .tested && $0.heldFixed == .basics })
    for link in first.links {
        #expect(link.effect.isFinite && link.falseSignRate.isFinite && link.interval.lowerBound.isFinite)
        #expect(link.lag != .twoHours && link.lag != .eightHours && link.lag != .threeDays)
        #expect((link.grade == .consistent) == (link.failed.isEmpty))
    }
    // Under 90 days nothing is a finding.
    let young = LinkModel.fit(Truth.person(seed: 42, TruthSpec(days: 60, links: Truth.ci)).input)
    #expect(!young.links.isEmpty && young.links.allSatisfy { $0.grade != .consistent })
    #expect(LinkModel.fit(Truth.person(seed: 42, TruthSpec(days: 30)).input).links.isEmpty)
}

@Test func untilTheGatesAreMetRunCarriesNoLink() {
    let person = Truth.person(seed: 42, TruthSpec(days: 120, links: Truth.ci))
    #expect(!LinkModel.passedItsGates && !LinkModel.selfLoggedMoodsCount && !LinkModel.comparesScreenTime)
    #expect(LinkModel.run(person.input) == ModelRun(links: [], days: 120))
    #expect(InsightsEngine.report(person.input).patterns.isEmpty)
}

@Test func withoutHealthThoseNodesAreAbsentAndTheRestRuns() {
    var spec = TruthSpec(days: 120, links: Truth.ci)
    spec.hasHealth = false
    let person = Truth.person(seed: 3, spec)
    let nodes = ModelTable(person.input).nodes
    #expect(!nodes.contains(.sleepAmount) && !nodes.contains(.recovery) && !nodes.contains(.movement))
    #expect(nodes.contains(.moodPleasantness) && nodes.contains(.habit("wine")))
    #expect(!LinkModel.fit(person.input).links.isEmpty)
}

@Test func anUnknownDayIsLeftOutNeverReadAsZero() {
    // Wine daily for 40 days, a fortnight of nothing logged, then daily again; the person has used clean days.
    var uses: [HabitUse] = []
    for n in 0..<100 where !(40..<54).contains(n) {
        uses.append(HabitUse(habitID: "wine", at: insightsWhen(insightsToday.adding(days: n - 99), 20), measure: 1 + Double(n % 3)))
    }
    let created = insightsWhen(insightsToday.adding(days: -99), 9)
    let journal = JournalDays(dayModel: insightsZone, habits: [HabitInfo(id: "wine", createdAt: created, archived: false)], uses: uses)
    let cleanDay = insightsToday.adding(days: 47 - 99)
    let column = ModelTable(InsightsInput(today: insightsToday, journal: journal, cleanDays: [cleanDay: ["wine"]])).values[.habit("wine")]!
    #expect(column[47] == 0)
    #expect(column[44].isNaN && column[50].isNaN)
    // Within 3 days of an entry the day is a day without.
    #expect(column[41] == 0 && column[52] == 0)
    // Before the person has marked any day clean, a day without is a zero, as it always was.
    let plain = ModelTable(InsightsInput(today: insightsToday, journal: journal)).values[.habit("wine")]!
    #expect(plain[44] == 0)
}

@Test func selfLoggedMoodsStayOutUntilTheirSwitch() {
    let person = Truth.person(seed: 8, TruthSpec(days: 120))
    let off = ModelTable(person.input)
    let on = ModelTable(person.input, selfLoggedMoods: true)
    #expect(off.selfLoggedMoods == 0 && on.selfLoggedMoods > 0 && off.drawnMoods == on.drawnMoods)
    let held = { (t: ModelTable) in t.values[.moodPleasantness]!.filter(\.isFinite).count }
    #expect(held(on) > held(off))
}

@Test func anUntimedMealNeverSetsWhenTheDayEndedEating() throws {
    var input = InsightsInput(today: insightsToday, journal: insightsJournal(days: 200))
    let mixed = insightsToday.adding(days: -10)
    let untimedOnly = insightsToday.adding(days: -5)
    var meals: [MealMoment] = []
    for n in 0..<200 {
        let day = insightsToday.adding(days: -n)
        if day != untimedOnly { meals.append(MealMoment(at: insightsWhen(day, 18 + n % 4))) }
    }
    meals.append(MealMoment(at: insightsWhen(mixed, 23), timed: false))
    meals.append(MealMoment(at: insightsWhen(untimedOnly, 23), timed: false))
    input.meals = meals
    let table = ModelTable(input)
    let column = try #require(table.values[.eatingTiming])
    let mixedAt = try #require(table.days.firstIndex(of: mixed))
    let untimedAt = try #require(table.days.firstIndex(of: untimedOnly))
    #expect(column[mixedAt] == Double((18 + 10 % 4) * 60))
    #expect(column[untimedAt].isNaN)
}
