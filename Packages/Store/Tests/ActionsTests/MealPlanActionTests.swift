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
    c.mealPlanCheck = { _, _, _, _ in nil }
    c.recipeTakes = { meal, kitchen, _ in
        kitchen.filter { k in meal.ingredients.contains { sameName($0.name) == sameName(k.item.name) } }.map { ($0.id, 400) }
    }
    return c
}

private func plan(_ s: MemoryFoodShelves) async -> JSONObject? { await s.read(.mealPlans).first { $0.id == "p1" }?.body }
private func meal(_ body: JSONObject?) -> JSONObject? { body?["days"]?.array?.first?.object?["meals"]?.array?.first?.object }

private func logged(_ j: MemoryJournal) async -> [Meal] {
    var out: [Meal] = []
    let docs: [StoreCollection: [String: StoredFields]] = await j.docs
    for id in (docs[.meals] ?? [:]).keys.sorted() {
        if let o = try? await j.record(.meals, id: id)?.opened, let meal = Meal.read(.object(o)) { out.append(meal) }
    }
    return out
}

private final class Answers: @unchecked Sendable {
    private let lock = NSLock()
    private var held: [Bool] = []
    var all: [Bool] { lock.withLock { held } }
    func add(_ on: Bool) { lock.withLock { held.append(on) } }
}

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
        let had = try #require(await logged(j).first)
        #expect(had.time == MealRules.clock(World.now, ctx: ctx()) && had.text == "Chilli")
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
        let answers = Answers()
        var c = ctx()
        c.kitchenAnswered = { answers.add($0) }
        let r = try await run.run(MealPlanHad.self, .init(planID: "p1", mealID: chilli), ctx: c)
        #expect(r.outcome == .applied)
        #expect(answers.all == [false])
        #expect(meal(await plan(shelves))?["made"] == nil)
        #expect(await shelves.read(.kitchenItems).first?.body == milk)
    }

    @Test func thePartnersOwnPortionIsLoggedAfterTheOtherMarkedItCookedAndTheKitchenIsTakenFromOnce() async throws {
        let (j, run, shelves) = try await world(home: household, portions: true)
        _ = try await run.run(MealPlanHad.self, .init(planID: "p1", mealID: chilli), ctx: ctx())
        var theirs = ctx()
        theirs.person = partner
        let second = try await run.run(MealPlanHad.self, .init(planID: "p1", mealID: chilli), ctx: theirs)
        #expect(second.outcome == .applied)
        let items = try await logged(j).map { try #require($0.items.first) }
        #expect(Set(items.map(\.amount)) == [1, 0.75])
        #expect(Set(items.compactMap { $0.nutrients.values[.kcal] }) == [600, 450])
        #expect(await shelves.read(.kitchenItems).first?.body["amount"]?.number == 600)
    }

    @Test func aDayAddsUpToAServingOfEachMealWithLeftoversAtTheirSourcesFigures() throws {
        func object(_ v: JSONValue, _ change: (inout JSONObject) -> Void) -> JSONValue {
            var o = v.object!
            change(&o)
            return .object(o)
        }
        let leftover = JSONValue.object(
            JSONObject(["slot": .string("lunch"), "name": .string("chilli"), "leftover": .string("2026-12-17")]))
        let child = object(dinner("Fish fingers")) {
            $0["childOnly"] = .bool(true)
            $0["children"] = .object(JSONObject(["c1": .int(1)]))
        }
        var body = planBody()
        body["days"] = .array([
            .object(JSONObject(["day": .string("2026-12-17"), "kcal": .int(1800), "meals": .array([dinner("Chilli")])])),
            .object(JSONObject(["day": .string(today), "meals": .array([leftover, dinner("Dal"), child])])),
        ])
        let plan = try #require(MealPlan.read(.object(body)))
        let total = plan.total(of: plan.days[1])
        #expect(total.kcal == 1200 && total.proteinG == 80)
        #expect(plan.target(of: plan.days[0]) == 1800 && plan.target(of: plan.days[1]) == 2200)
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

// A dish picked by hand carries the confirmed milk form of the planned meal it was picked from.

private final class SeenExtras: @unchecked Sendable {
    private let lock = NSLock()
    private var held: MealExtras?
    var value: MealExtras? { lock.withLock { held } }
    func set(_ e: MealExtras?) { lock.withLock { held = e } }
}

private let earlierDay = "2026-12-08"
private let earlierPie = PlannedMealRef(week: "2026-12-07", day: earlierDay, slot: .dinner, name: "Fish pie").id
private let newPie = PlannedMealRef(week: "2026-12-14", day: today, slot: .dinner, name: "Fish pie").id

private func pie(_ ingredients: [String]) -> MealPlanEditMeal.Dish {
    MealPlanEditMeal.Dish(
        name: "Fish pie", servings: 2, per: ["kcal": 550, "proteinG": 38, "carbG": 45, "fatG": 20, "fibreG": 5], minutes: 40,
        ingredients: ingredients.map { .init(name: $0, amount: 300, unit: "g") }, steps: ["Boil.", "Mash.", "Bake."])
}

private func formWorld(form: String?) async throws -> (ActionRunner, MemoryFoodShelves) {
    let (j, run) = try await World.journal()
    let earlier = JSONObject([
        "slot": .string("dinner"), "name": .string("Fish pie"), "servings": .int(2),
        "per": .object(JSONObject(["kcal": .int(550), "proteinG": .int(38), "carbG": .int(45), "fatG": .int(20), "fibreG": .int(5)])),
        "minutes": .int(40), "ingredients": .array([.object(JSONObject(["name": .string("cod"), "amount": .int(400), "unit": .string("g")]))]),
        "steps": .array([.string("Boil."), .string("Mash."), .string("Bake.")]),
    ])
    let earlierPlan = JSONObject([
        "v": .int(1), "weekStart": .string("2026-12-07"), "kcal": .int(2200),
        "days": .array([.object(JSONObject(["day": .string(earlierDay), "meals": .array([.object(earlier)])]))]), "at": .int(2),
    ])
    var extra = JSONObject()
    if let form { extra["milkForm"] = .string(form) }
    let extras = JSONObject(["v": .int(1), "meals": .object(JSONObject([earlierPie: .object(extra)]))])
    let shelves = MemoryFoodShelves(
        home: .own(uid: World.person),
        docs: [
            ShelfDoc(shelf: .mealPlans, id: "p0", body: earlierPlan, createdAtMs: 1),
            ShelfDoc(shelf: .mealExtras, id: "p0", body: extras, createdAtMs: 1),
            ShelfDoc(shelf: .mealPlans, id: "p1", body: planBody(), createdAtMs: 9),
        ])
    await j.use(shelves)
    return (run, shelves)
}

private func seeing(_ seen: SeenExtras, via: LoggedVia = .sheet) -> ActionContext {
    var c = World.ctx(via: via)
    c.mealPlanCheck = { _, _, _, extras in
        seen.set(extras)
        return nil
    }
    return c
}

@Suite struct CarriedFormTests {
    @Test func aPickCopiesTheConfirmedFormFromThePlanItCameFromAndUndoTakesItBack() async throws {
        let (run, shelves) = try await formWorld(form: "free")
        let seen = SeenExtras()
        let input = MealPlanEditMeal.Input(
            day: today, slot: "dinner", mealID: chilli, dish: pie(["Cod"]), formFrom: .init(planId: "p0", mealId: earlierPie))
        let r = try await run.run(MealPlanEditMeal.self, input, ctx: seeing(seen), confirmed: true)
        #expect(r.outcome == .applied, "\(r.outcome)")
        #expect(seen.value?[newPie]?.milkForm == "free")
        let stored = try #require(await shelves.read(.mealExtras).first { $0.id == "p1" })
        #expect(MealExtras.read(.object(stored.body))?[newPie]?.milkForm == "free")
        #expect(try await run.undo(try #require(r.undo), ctx: World.ctx()).outcome == .applied)
        #expect(await shelves.read(.mealExtras).first { $0.id == "p1" } == nil)
        #expect(await plan(shelves) == planBody())
    }

    @Test func noConfirmedFormOrAnotherRecipeCarriesNothing() async throws {
        for (form, ingredients) in [(nil, ["Cod"]), ("free", ["Cod", "Cream"])] as [(String?, [String])] {
            let (run, shelves) = try await formWorld(form: form)
            let seen = SeenExtras()
            let input = MealPlanEditMeal.Input(
                day: today, slot: "dinner", mealID: chilli, dish: pie(ingredients), formFrom: .init(planId: "p0", mealId: earlierPie))
            #expect(try await run.run(MealPlanEditMeal.self, input, ctx: seeing(seen), confirmed: true).outcome == .applied)
            #expect(seen.value?[newPie]?.milkForm == nil)
            #expect(await shelves.read(.mealExtras).first { $0.id == "p1" } == nil)
        }
    }

    @Test func theCoachCannotNameASource() async throws {
        let (run, _) = try await formWorld(form: "free")
        let input = MealPlanEditMeal.Input(
            day: today, slot: "dinner", mealID: chilli, dish: pie(["Cod"]), formFrom: .init(planId: "p0", mealId: earlierPie))
        for via in [LoggedVia.coach, .spoken] {
            #expect(try await run.run(MealPlanEditMeal.self, input, ctx: seeing(SeenExtras(), via: via), confirmed: true).outcome == .refused([.shape]))
        }
    }

    @Test func theSourceIsTheRecipesFirstPlanWithAForm() throws {
        let (earlierPlan, laterPlan) = try plansForSource()
        let plans: [(id: String, plan: MealPlan, extras: MealExtras?)] = [
            ("p1", laterPlan.0, laterPlan.1), ("p0", earlierPlan.0, earlierPlan.1),
        ]
        let recipe = try #require(PlannedMealRef.all(in: laterPlan.0).first?.meal)
        let source = try #require(CarriedForm.source(named: "fish  PIE", recipe: recipe, plans: plans))
        #expect(source.planID == "p0")
        #expect(source.form == "free")
        let none = CarriedForm.source(named: "Fish pie", recipe: recipe, plans: [("p1", laterPlan.0, nil)])
        #expect(none == nil)
    }
}

private func plansForSource() throws -> ((MealPlan, MealExtras?), (MealPlan, MealExtras?)) {
    func plan(_ week: String, _ day: String) throws -> MealPlan {
        var body = planBody()
        body["weekStart"] = .string(week)
        var d = body["days"]!.array![0].object!
        d["day"] = .string(day)
        var m = d["meals"]!.array![0].object!
        m["name"] = .string("Fish pie")
        d["meals"] = .array([.object(m)])
        body["days"] = .array([.object(d)])
        return try #require(MealPlan.read(.object(body)))
    }
    let early = try plan("2026-12-07", earlierDay)
    let later = try plan("2026-12-14", today)
    func extras(_ id: String, _ form: String) -> MealExtras? {
        MealExtras.read(.object(JSONObject(["v": .int(1), "meals": .object(JSONObject([id: .object(JSONObject(["milkForm": .string(form)]))]))])))
    }
    return ((early, extras(earlierPie, "free")), (later, extras(newPie, "free")))
}
