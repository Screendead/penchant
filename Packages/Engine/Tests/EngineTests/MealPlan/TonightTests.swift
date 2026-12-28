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
        #expect(tonight?.waits == true)
        let log = Meal.read(.object(JSONObject([
            "v": .int(1), "day": .string("2026-12-10"), "text": .string("Half the salmon  traybake"), "items": .array([]), "at": .int(5),
        ])))!
        let had = Tonight.of(plans: [("2026-12-07", plan)], kitchen: [], log: [("m", log)], today: DayKey(parsing: "2026-12-10")!)
        #expect(had?.eaten == true && had?.waits == false)
        #expect(Tonight.of(plans: [("2026-12-07", plan)], kitchen: [], today: DayKey(parsing: "2026-12-12")!) == nil)
    }

    @Test func dishesYouveHadAreTheLatestRecipeOfEachNameUpToToday() {
        let older = PlanFixtures.plan(dinners: [("2026-12-07", "Chilli"), ("2026-12-08", "chilli "), ("2026-12-12", "Curry")])
        var json = older.json
        var days = json["days"]!.array!
        var day = days[1].object!
        var meal = day["meals"]!.array![0].object!
        meal["made"] = .object(JSONObject(["at": .int(77), "by": .string("uid-1")]))
        day["meals"] = .array([.object(meal)])
        days[1] = .object(day)
        json["days"] = .array(days)
        json["at"] = .int(9)
        let later = MealPlan.read(.object(json))!
        let dishes = DishesHad.of([older, later], today: DayKey(parsing: "2026-12-10")!)
        #expect(dishes.map(\.meal.name) == ["chilli"])
        #expect(dishes.first?.planned == 2)
        #expect(dishes.first?.made == 1)
        #expect(dishes.first?.lastMadeMs == 77)
    }
}
