import Foundation
import Store
import Testing

@testable import Engine

@Suite struct KitchenTakeTests {
    @Test func takingPartLeavesTheRestAndTakingAllLeavesNothing() {
        let milk = PlanFixtures.item("Oat milk", amount: 1000, unit: "ml")
        #expect(KitchenTake.takeFrom(milk, take: 250, atMs: 9, via: .person)?.amount == 750)
        #expect(KitchenTake.takeFrom(milk, take: 1000, atMs: 9) == nil)
        #expect(KitchenTake.takeFrom(milk, take: nil, atMs: 9) == nil)
    }

    @Test func useFirstIsTheSoonestThreeWithinTwoDays() {
        let today = DayKey(parsing: "2026-12-10")!
        let kitchen = [
            PlanFixtures.entry("a", PlanFixtures.item("Spinach", useBy: "2026-12-11")),
            PlanFixtures.entry("b", PlanFixtures.item("Yoghurt", useBy: "2026-12-13")),
            PlanFixtures.entry("c", PlanFixtures.item("Salmon", useBy: "2026-12-10")),
            PlanFixtures.entry("d", PlanFixtures.item("Rice")),
            PlanFixtures.entry("e", PlanFixtures.item("Ham", useBy: "2026-12-09")),
        ]
        #expect(KitchenTake.useFirst(kitchen, today: today).map(\.id) == ["c", "a"])
    }
}
