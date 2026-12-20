import Foundation
import Store
import Testing

@testable import Actions

// The meal plan's actions over `MemoryFoodShelves`: the frozen plan changed key by key, "I had this" once
// however many log it, a household's mark refused offline with the meal still logged, and Undo.

private let partner = "uid-2"
private let household = ShelfHome.household(hid: "h1", members: [World.person, partner])
private let today = "2026-12-18"

private func dinner(_ name: String, portions: Bool = false) -> JSONValue {
    var o = JSONObject([
        "slot": .string("dinner"), "time": .string("19:00"), "name": .string(name), "servings": .int(4),
        "per": .object(JSONObject(["kcal": .int(600), "proteinG": .int(40), "carbG": .int(50), "fatG": .int(22), "fibreG": .int(8)])),
        "minutes": .int(30),
        "ingredients": .array([.object(JSONObject(["name": .string("Oat milk"), "amount": .int(400), "unit": .string("ml")]))]),
        "steps": .array([.string("Heat."), .string("Stir."), .string("Serve.")]),
    ])
    if portions { o["portions"] = .object(JSONObject([World.person: .int(1), partner: .double(0.75)])) }
    return .object(o)
}

private func planBody(portions: Bool = false) -> JSONObject {
    JSONObject([
        "v": .int(1), "weekStart": .string("2026-12-14"), "kcal": .int(2200), "kcals": portions ? .object(JSONObject([partner: .int(1800)])) : .null,
        "days": .array([.object(JSONObject(["day": .string(today), "meals": .array([dinner("Chilli", portions: portions)])]))]),
        "at": .int(5), "laterKey": .string("kept"),
    ]).filtered
}

private extension JSONObject {
    var filtered: JSONObject { JSONObject(entries: entries.filter { !$0.value.isNull }.map { ($0.key, $0.value) }) }
}

private let milk = JSONObject([
    "v": .int(1), "name": .string("Oat milk"), "place": .string("fridge"), "amount": .int(1000), "unit": .string("ml"),
    "at": .int(50), "via": .string("coach"),
])

private func world(home: ShelfHome = .own(uid: World.person), portions: Bool = false) async throws
    -> (MemoryJournal, ActionRunner, MemoryFoodShelves)
{
    let (j, run) = try await World.journal()
    let shelves = MemoryFoodShelves(home: home, docs: [
        ShelfDoc(shelf: .mealPlans, id: "p1", body: planBody(portions: portions), rev: home.shared ? 3 : nil, createdAtMs: 9),
        ShelfDoc(shelf: .kitchenItems, id: "k1", body: milk, rev: home.shared ? 1 : nil, createdAtMs: 9),
    ])
    await j.use(shelves)
    return (j, run, shelves)
}

private let chilli = PlannedMealRef(week: "2026-12-14", day: today, slot: .dinner, name: "Chilli").id

private func ctx() -> ActionContext {
    var c = World.ctx()
    c.mealPlanCheck = { _, _, _ in nil }
    c.recipeTakes = { meal, kitchen, _ in
        kitchen.filter { k in meal.ingredients.contains { sameName($0.name) == sameName(k.item.name) } }.map { ($0.id, 400) }
    }
    return c
}

private func plan(_ s: MemoryFoodShelves) async -> JSONObject? { await s.read(.mealPlans).first { $0.id == "p1" }?.body }
private func meal(_ body: JSONObject?) -> JSONObject? { body?["days"]?.array?.first?.object?["meals"]?.array?.first?.object }

@Suite struct MealPlanActionTests {
    @Test func iHadThisLogsTakesAndMarksKeepingEveryStoredKeyAndUndoPutsItAllBack() async throws {
        let (j, run, shelves) = try await world()
        let r = try await run.run(MealPlanHad.self, .init(planID: "p1", mealID: chilli), ctx: ctx())
        #expect(r.outcome == .applied, "\(r.outcome) \(r.words)")
        #expect(r.words == "Had Chilli.")
        let after = try #require(await plan(shelves))
        #expect(after["laterKey"] == .string("kept"))
        #expect(meal(after)?["made"] == .object(JSONObject(["at": .int(PlanRules.ms(World.now)), "by": .string(World.person)])))
        #expect(meal(after)?["per"]?.object?["kcal"] == .int(600))
        #expect(await shelves.read(.kitchenItems).first?.body["amount"]?.number == 600)
        #expect(await j.docs[.meals]?.count == 1)
        #expect(try await run.undo(try #require(r.undo), ctx: ctx()).outcome == .applied)
        #expect(await plan(shelves) == planBody())
        #expect(await shelves.read(.kitchenItems).first?.body == milk)
    }

    @Test func aMealMarkedAlreadyIsLoggedAndTakesNothing() async throws {
        let (_, run, shelves) = try await world()
        _ = try await run.run(MealPlanHad.self, .init(planID: "p1", mealID: chilli), ctx: ctx())
        let second = try await run.run(MealPlanHad.self, .init(planID: "p1", mealID: chilli), ctx: ctx())
        #expect(second.outcome == .applied)
        #expect(await shelves.read(.kitchenItems).first?.body["amount"]?.number == 600)
    }

    @Test func offlineInAHouseholdTheMealIsLoggedAndTheKitchenLeft() async throws {
        let (_, run, shelves) = try await world(home: household, portions: true)
        await shelves.setReached(false)
        let r = try await run.run(MealPlanHad.self, .init(planID: "p1", mealID: chilli), ctx: ctx())
        #expect(r.outcome == .applied)
        #expect(meal(await plan(shelves))?["made"] == nil)
        #expect(await shelves.read(.kitchenItems).first?.body == milk)
    }

    @Test func withNoKitchenTakesTheMealIsLoggedAndNotMarked() async throws {
        let (_, run, shelves) = try await world()
        var c = ctx()
        c.recipeTakes = nil
        #expect(try await run.run(MealPlanHad.self, .init(planID: "p1", mealID: chilli), ctx: c).outcome == .applied)
        #expect(meal(await plan(shelves))?["made"] == nil)
    }

    @Test func theCookIsAHouseholdsAlone() async throws {
        let (_, aloneRun, _) = try await world()
        let alone = try await aloneRun.run(MealPlanSetCook.self, .init(planID: "p1", mealID: chilli, cooks: [World.person]), ctx: ctx())
        #expect(alone.outcome == .refused([.notHousehold]))
        let (_, run, shelves) = try await world(home: household, portions: true)
        let r = try await run.run(MealPlanSetCook.self, .init(planID: "p1", mealID: chilli, cooks: [partner, World.person]), ctx: ctx())
        #expect(r.outcome == .applied)
        let cooks = meal(await plan(shelves))?["cook"]?.array?.compactMap(\.string)
        #expect(cooks == [World.person, partner].sorted { $0.utf16.lexicographicallyPrecedes($1.utf16) })
        #expect(await plan(shelves)?["laterKey"] == .string("kept"))
    }

    @Test func aDishChosenByHandReplacesTheSlotKeepingItsTimeAndIsRefusedWithoutTheChecks() async throws {
        let (_, run, shelves) = try await world()
        let dish = MealPlanEditMeal.Dish(
            name: "Fish pie", servings: 2, per: ["kcal": 550, "proteinG": 38, "carbG": 45, "fatG": 20, "fibreG": 5], minutes: 40,
            ingredients: [.init(name: "Cod", amount: 300, unit: "g")], steps: ["Boil.", "Mash.", "Bake."])
        let input = MealPlanEditMeal.Input(day: today, slot: "dinner", mealID: chilli, dish: dish)
        var unchecked = ctx()
        unchecked.mealPlanCheck = nil
        #expect(try await run.run(MealPlanEditMeal.self, input, ctx: unchecked, confirmed: true).outcome == .refused([.planCheck]))
        let r = try await run.run(MealPlanEditMeal.self, input, ctx: ctx(), confirmed: true)
        #expect(r.outcome == .applied)
        let after = try #require(await plan(shelves))
        #expect(meal(after)?["name"] == .string("Fish pie"))
        #expect(meal(after)?["time"] == .string("19:00"))
        #expect(after["laterKey"] == .string("kept"))
        #expect(try await run.undo(try #require(r.undo), ctx: ctx()).outcome == .applied)
        #expect(await plan(shelves) == planBody())
    }

    @Test func aWeekWithNoPlanGetsOneWithTheMondayAsItsIdInAHousehold() async throws {
        let (_, run, shelves) = try await world(home: household, portions: true)
        let dish = MealPlanEditMeal.Dish(
            name: "Soup", servings: 2, per: ["kcal": 300, "proteinG": 15, "carbG": 40, "fatG": 9, "fibreG": 6], minutes: 20,
            ingredients: [.init(name: "Leeks", amount: 2, unit: "item")], steps: ["Chop.", "Simmer.", "Blend."])
        let r = try await run.run(MealPlanEditMeal.self, .init(day: "2026-12-22", slot: "dinner", dish: dish), ctx: ctx(), confirmed: true)
        #expect(r.outcome == .applied)
        let made = try #require(await shelves.read(.mealPlans).first { $0.id == "2026-12-21" })
        let read = try #require(MealPlan.read(.object(made.body)))
        #expect(read.days.first?.meals.first?.portions.count == 2)
        #expect(read.kcal == MealPlanRules.handKcal)
    }
}
