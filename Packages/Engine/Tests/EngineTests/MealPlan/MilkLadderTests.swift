import Foundation
import Store
import Testing

@testable import Engine

/// The fixture cases of `food-and-household.md` 11a are their owner's to add (`ladder_fixture.json`, run here and by
/// `npm --prefix functions test`). These hold whatever the table says.
@Suite struct MilkLadderTests {
    static let chart = LadderChart(
        id: "test", version: 1, source: "a test chart, not a clinical one",
        steps: [
            .init(name: "Step 1", forms: ["a"], examples: []), .init(name: "Step 2", forms: ["a", "b"], examples: []),
        ])

    @Test func aFoodWithNoFormIsNeverOffered() {
        #expect(!MilkLadder.allows(nil, step: 2, chart: Self.chart))
        #expect(!MilkLadder.allows(MilkForm(""), step: 2, chart: Self.chart))
    }

    @Test func aStepAllowsOnlyTheFormsItLists() {
        #expect(MilkLadder.allows(.free, step: 0, chart: nil))
        #expect(MilkLadder.allows(.form("a"), step: 1, chart: Self.chart))
        #expect(!MilkLadder.allows(.form("b"), step: 1, chart: Self.chart))
        #expect(MilkLadder.allows(.form("b"), step: 2, chart: Self.chart))
        #expect(!MilkLadder.allows(.form("a"), step: 0, chart: Self.chart))
        #expect(!MilkLadder.allows(.form("a"), step: 3, chart: Self.chart))
        #expect(!MilkLadder.allows(.form("a"), step: 1, chart: nil))
    }

    @Test func anEmptyTableMakesEveryStepActAsNone() {
        #expect(LadderTable.empty.chart(id: "test", version: 1) == nil)
    }

    @Test func loweringTakesOffEveryMealTheChildMayNoLongerHave() {
        let plan = PlanFixtures.plan(dinners: [("2026-12-10", "Lasagne"), ("2026-12-11", "Dal")], children: ["c"])
        let lasagne = PlannedMealRef(week: "2026-12-07", day: "2026-12-10", slot: .dinner, name: "Lasagne")
        let dal = PlannedMealRef(week: "2026-12-07", day: "2026-12-11", slot: .dinner, name: "Dal")
        var b = MealExtra()
        b.milkForm = "b"
        var free = MealExtra()
        free.milkForm = "free"
        let extras = MealExtras(meals: [(lasagne.id, b), (dal.id, free)])
        #expect(MilkLadder.needsSwap(plan, extras: extras, childID: "c", step: 2, chart: Self.chart).isEmpty)
        #expect(MilkLadder.needsSwap(plan, extras: extras, childID: "c", step: 1, chart: Self.chart) == [lasagne])
        #expect(MilkLadder.needsSwap(plan, extras: nil, childID: "c", step: 2, chart: Self.chart) == [lasagne, dal])
    }
}
