import Foundation
import Store
import Testing

@testable import Engine

@Suite struct TonightTests {
    @Test func tonightIsTodaysDinnerWithWhatToUseFirst() {
        let plan = PlanFixtures.plan(dinners: [("2026-12-09", "Chilli"), ("2026-12-10", "Salmon traybake")])
        let kitchen = [PlanFixtures.entry("a", PlanFixtures.item("Spinach", useBy: "2026-12-11"))]
        let tonight = Tonight.of(plans: [("2026-12-07", plan)], kitchen: kitchen, today: DayKey(parsing: "2026-12-10")!)
        #expect(tonight?.meal.name == "Salmon traybake")
        #expect(tonight?.ref.id.hasPrefix("2026-12-10.dinner.") == true)
        #expect(tonight?.useFirst.map(\.id) == ["a"])
        #expect(tonight?.eaten == false)
        #expect(Tonight.of(plans: [("2026-12-07", plan)], kitchen: [], today: DayKey(parsing: "2026-12-12")!) == nil)
    }
}
