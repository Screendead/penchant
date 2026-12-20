import Foundation
import Store
import Testing

@testable import Actions

private func plan(cook: String? = nil, leftoverTuesday: Bool = false) -> JSONObject {
    func meal(_ name: String, leftover: Bool = false) -> JSONValue {
        var o = JSONObject([
            "slot": .string("dinner"), "time": .string("19:00"), "name": .string(name), "servings": .int(2),
            "per": .object(JSONObject(["kcal": .int(600), "proteinG": .int(40), "carbG": .int(50), "fatG": .int(22), "fibreG": .int(8)])),
            "minutes": .int(30),
            "ingredients": .array([.object(JSONObject(["name": .string("salmon"), "amount": .int(300), "unit": .string("g")]))]),
            "steps": .array([.string("Heat the oven."), .string("Roast."), .string("Serve.")]),
        ])
        if let cook { o["cook"] = .array([.string(cook)]) }
        if leftover {
            o = JSONObject(["slot": .string("dinner"), "time": .string("19:00"), "name": .string(name), "leftover": .string("2026-12-07")])
        }
        return .object(o)
    }
    let days: [JSONValue] = [
        .object(JSONObject(["day": .string("2026-12-07"), "meals": .array([meal("Dal")])])),
        .object(JSONObject(["day": .string("2026-12-08"), "meals": .array([meal("Dal", leftover: leftoverTuesday)])])),
    ]
    return JSONObject(["v": .int(1), "weekStart": .string("2026-12-07"), "kcal": .int(2200), "days": .array(days), "at": .int(5)])
}

private extension JSONObject {
    var days0Meal: JSONObject? { self["days"]?.array?[0].object?["meals"]?.array?[0].object }
}

private func ref(_ day: String) -> PlannedMealRef { PlannedMealRef(week: "2026-12-07", day: day, slot: .dinner, name: "Dal") }

private func save(_ day: String, cook: String?) -> DinnersSave.Meal {
    DinnersSave.Meal(
        mealId: ref(day).id, cook: cook, prepStart: "18:30", prepMinutes: 30, eaters: ["a", "kid"], saved: [],
        blocks: [.init(kind: .prep, who: "a", start: 10, end: 20), .init(kind: .eat, who: "a", start: 20, end: 30)],
        portions: [.init(who: "a", grams: 450)])
}

@Test func savingTheWeekSetsTheCookKeyByKeyAndTheRestInExtras() async throws {
    let (j, run) = try await World.journal()
    var extra = MealExtra()
    extra.tags = ["Milk-free"]
    let shelves = MemoryFoodShelves(
        home: .household(hid: "h", members: ["a", "b"]),
        docs: [
            ShelfDoc(shelf: .mealPlans, id: "2026-12-07", body: plan(cook: "b", leftoverTuesday: true), rev: 3),
            ShelfDoc(shelf: .mealExtras, id: "2026-12-07", body: MealExtras(meals: [(ref("2026-12-07").id, extra)]).json, rev: 1),
        ])
    await j.use(shelves)
    let r = try await run.run(
        DinnersSave.self, .init(planId: "2026-12-07", meals: [save("2026-12-07", cook: "a"), save("2026-12-08", cook: "a")]), ctx: World.ctx())
    #expect(r.outcome == .applied)

    let stored = try #require(await shelves.read(.mealPlans).first)
    #expect(stored.rev == 4)
    let days = try #require(stored.body["days"]?.array)
    let monday = try #require(days[0].object?["meals"]?.array?[0].object)
    #expect(monday["cook"] == .array([.string("a")]))
    var before = try #require(plan(cook: "b").days0Meal)
    var after = monday
    before["cook"] = nil
    after["cook"] = nil
    #expect(after == before, "every other key stays as stored")
    let tuesday = try #require(days[1].object?["meals"]?.array?[0].object)
    #expect(tuesday["cook"] == nil, "a leftover never takes a cook: the frozen app refuses it")
    #expect(MealPlan.read(.object(stored.body)) != nil)

    let extras = try #require(await shelves.read(.mealExtras).first.flatMap { MealExtras.read(.object($0.body)) })
    let mon = try #require(extras[ref("2026-12-07").id])
    #expect(mon.tags == ["Milk-free"], "what the planner stored stays")
    #expect(mon.prepStart == "18:30" && mon.eaters == ["a", "kid"] && mon.blocks.count == 2)
    #expect(mon.portions.map(\.grams) == [450])
}

@Test func aPersonalPlanNeverTakesACookAndOfflineAHouseholdSavesNothing() async throws {
    let (j, run) = try await World.journal()
    let own = MemoryFoodShelves(home: .own(uid: "u"), docs: [ShelfDoc(shelf: .mealPlans, id: "p", body: plan())])
    await j.use(own)
    _ = try await run.run(DinnersSave.self, .init(planId: "p", meals: [save("2026-12-07", cook: "u")]), ctx: World.ctx())
    #expect(await own.read(.mealPlans).first?.body == plan())
    #expect(await own.read(.mealExtras).count == 1)

    let shared = MemoryFoodShelves(
        home: .household(hid: "h", members: ["a", "b"]), docs: [ShelfDoc(shelf: .mealPlans, id: "w", body: plan(), rev: 1)])
    await shared.setReached(false)
    await j.use(shared)
    await #expect(throws: ShelfError.notReached) {
        try await run.run(DinnersSave.self, .init(planId: "w", meals: [save("2026-12-07", cook: "a")]), ctx: World.ctx())
    }
    #expect(await shared.read(.mealExtras).isEmpty)
}

@Test func theDinnerTimeGoesOnTheHouseholdShelfOrInAppState() async throws {
    let (j, run) = try await World.journal()
    _ = try await run.run(DinnerSetTime.self, .init(minute: 18 * 60 + 30), ctx: World.ctx())
    #expect(try await j.appState()?.state.dinnerMinute == 18 * 60 + 30)

    let shared = MemoryFoodShelves(
        home: .household(hid: "h", members: ["a", "b"]),
        docs: [ShelfDoc(shelf: .dinner, id: "dinner", body: JSONObject(["v": .int(1), "minute": .int(1140), "later": .bool(true)]), rev: 2)])
    await j.use(shared)
    let r = try await run.run(DinnerSetTime.self, .init(minute: 1200), ctx: World.ctx())
    #expect(r.words == "Dinner at 20:00.")
    let doc = try #require(await shared.read(.dinner).first)
    #expect(doc.rev == 3 && doc.body["minute"] == .int(1200) && doc.body["later"] == .bool(true))
}

@Test func eveningSpansAreWrittenOnlyWhenChangedAndDeletedWhenOff() async throws {
    let (j, run) = try await World.journal()
    let shared = MemoryFoodShelves(home: .household(hid: "h", members: ["uid-1", "b"]))
    await j.use(shared)
    let span = BusySpan(startMs: 100, endMs: 200)
    let ctx = World.ctx()
    _ = try await run.run(EveningSpansShare.self, .init(spans: [span]), ctx: ctx)
    _ = try await run.run(EveningSpansShare.self, .init(spans: [span]), ctx: ctx)
    let doc = try #require(await shared.read(.eveningSpans).first)
    #expect(doc.id == ctx.person && doc.rev == 1)
    #expect(EveningSpans.read(.object(doc.body))?.spans == [span])
    _ = try await run.run(EveningSpansShare.self, .init(spans: nil), ctx: ctx)
    #expect(await shared.read(.eveningSpans).isEmpty)
}
