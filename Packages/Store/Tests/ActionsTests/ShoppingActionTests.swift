import Foundation
import Store
import Testing

@testable import Actions

// The tick's write side against vector 36's `tickInto` cases, and what each shopping and spend action leaves on the
// shelves: alone, in a household, and with keys this build does not know.

private let tickCases: [JSONObject] = {
    let url = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("fixtures/known-answers/36-shopping.json")
    let cases = (try? Data(contentsOf: url)).flatMap { try? JSON.decode($0) }?.object?["cases"]?.array ?? []
    return cases.compactMap(\.object)
}()

@Test func tickIntoMatchesTheFrozenApp() throws {
    let kitchen = try #require(tickCases.first { $0["part"]?.string == "list" }?["kitchen"]?.array).compactMap { row -> ShelfDoc? in
        guard let o = row.object, let id = o["id"]?.string, let body = o["item"]?.object else { return nil }
        return ShelfDoc(shelf: .kitchenItems, id: id, body: body, createdAtMs: o["createdAt"]?.int)
    }
    let now = Date(timeIntervalSince1970: 0)
    let ticks = tickCases.filter { $0["part"]?.string == "tick" }
    #expect(ticks.count == 6)
    for c in ticks {
        let name = c["name"]!.string!
        let t = ShoppingRules.tickInto(
            kitchen, name: c["line"]!.string!, amount: c["amount"]?.number, unit: c["unit"]?.string, newID: "newId", now: now)
        #expect(t.id == c["id"]?.string, "\(name): id")
        #expect((t.doc == nil) == (c["creates"] == .bool(true)), "\(name): creates")
        #expect(numbersEqual(.object(t.tick), c["tick"]), "\(name): tick")
        var want = try #require(c["entry"]?.object)
        var got = t.body
        for k in ["at", "v"] {
            want[k] = nil
            got[k] = nil
        }
        #expect(numbersEqual(.object(got), .object(want)), "\(name): entry")
    }
}

/// Equal as JSON with every number compared by value, as the Dart writes 2 where Swift keeps 2.0.
private func numbersEqual(_ a: JSONValue, _ b: JSONValue?) -> Bool {
    guard let b else { return false }
    if let x = a.number, let y = b.number { return x == y }
    if let x = a.object, let y = b.object {
        return Set(x.keys) == Set(y.keys) && x.keys.allSatisfy { numbersEqual(x[$0]!, y[$0]) }
    }
    return a == b
}

private let planAt: Int64 = 1_765_800_000_000

private func plan(ticks: JSONObject? = nil) -> ShelfDoc {
    ShelfDoc(
        shelf: .mealPlans, id: "plan-1", body: JSONObject(["v": .int(1), "weekStart": .string("2026-12-14"), "at": .int(planAt)]),
        rev: nil, createdAtMs: 1, ticks: ticks)
}

private func item(_ id: String, _ name: String, _ amount: Double?, _ unit: String?, place: String = "cupboard", extra: Bool = false)
    -> ShelfDoc
{
    var o = JSONObject(["v": .int(1), "name": .string(name), "place": .string(place)])
    if let amount, let unit {
        o["amount"] = .double(amount)
        o["unit"] = .string(unit)
    }
    o["at"] = .int(1)
    o["via"] = .string("coach")
    if extra { o["later"] = .string("kept") }
    return ShelfDoc(shelf: .kitchenItems, id: id, body: o, createdAtMs: 1)
}

private func setUp(_ home: ShelfHome = .own(uid: "u"), docs: [ShelfDoc]) async -> (MemoryJournal, ActionRunner, MemoryFoodShelves) {
    let j = MemoryJournal(sealer: World.sealer, now: World.now)
    let shelves = MemoryFoodShelves(home: home, docs: docs.map { d in
        var d = d
        if home.shared { d.rev = 1 }
        return d
    })
    await j.use(shelves)
    return (j, ActionRunner(journal: j, sealer: World.sealer), shelves)
}

private func applied<A: Action>(_ r: ActionRunner, _ a: A.Type, _ i: A.Input) async throws {
    let receipt = try await r.run(a, i, ctx: World.ctx(), confirmed: true)
    #expect(receipt.outcome == .applied, "\(a.id): \(receipt.words)")
}

@Test func aTickGoesIntoTheKitchenAndOnlyTheTicksFieldChanges() async throws {
    let (_, r, shelves) = await setUp(docs: [plan(), item("k1", "Onion", 1, "item", extra: true)])
    try await applied(r, ShoppingTick.self, .init(line: "onion|item", planId: "plan-1", name: "onion", amount: 2, unit: "item"))
    let k1 = try #require(try await shelves.doc(.kitchenItems, id: "k1"))
    #expect(k1.body["amount"] == .double(3))
    #expect(k1.body["via"] == .string("person"))
    #expect(k1.body["later"] == .string("kept"))
    let p = try #require(try await shelves.doc(.mealPlans, id: "plan-1"))
    #expect(p.body == plan().body)
    #expect(p.ticks?["lines"]?.object?["onion|item"]?.object == JSONObject(["item": .string("k1"), "added": .double(2), "unit": .string("item")]))
    #expect(p.ticks?["pending"] == nil)

    try await applied(r, ShoppingUntick.self, .init(line: "onion|item", planId: "plan-1", name: "onion"))
    #expect(try await shelves.doc(.kitchenItems, id: "k1")?.body["amount"] == .double(1))
    #expect(try await shelves.doc(.mealPlans, id: "plan-1")?.ticks?["lines"]?.object?.isEmpty == true)
}

@Test func aTickOfSomethingNewMakesAnItemWhereItsNameIsKept() async throws {
    let (_, r, shelves) = await setUp(docs: [plan(), item("k1", "Milk", 1000, "ml", place: "fridge")])
    try await applied(r, ShoppingTick.self, .init(line: "milk|item", planId: "plan-1", name: "Milk", amount: 2, unit: "item"))
    let made = try await shelves.read(.kitchenItems).first { $0.id != "k1" }
    #expect(made?.body["place"] == .string("fridge"))
    #expect(made?.body["unit"] == .string("item"))
    try await applied(r, ShoppingUntick.self, .init(line: "milk|item", planId: "plan-1", name: "Milk"))
    #expect(try await shelves.read(.kitchenItems).map(\.id) == ["k1"])
}

@Test func inAHouseholdATickWaitsInPendingAndTheKitchenIsNotTouched() async throws {
    let home = ShelfHome.household(hid: "h", members: ["u", "p"])
    let (_, r, shelves) = await setUp(home, docs: [plan(), item("k1", "Onion", 1, "item")])
    await shelves.setReached(false)
    try await applied(r, ShoppingTick.self, .init(line: "onion|item", planId: "plan-1", name: "onion", amount: 2, unit: "item"))
    #expect(try await shelves.doc(.kitchenItems, id: "k1")?.body["amount"] == .double(1))
    let ticks = try #require(try await shelves.doc(.mealPlans, id: "plan-1")?.ticks)
    let pending = try #require(ticks["pending"]?.array?.first?.object)
    #expect(pending["item"] == .string("k1") && pending["take"] == .bool(false) && pending["added"] == .double(2))
    #expect(pending["id"]?.string?.count == 12)
    try await applied(r, ShoppingUntick.self, .init(line: "onion|item", planId: "plan-1", name: "onion"))
    let after = try #require(try await shelves.doc(.mealPlans, id: "plan-1")?.ticks)
    #expect(after["pending"]?.array?.count == 2)
    #expect(after["pending"]?.array?.last?.object?["take"] == .bool(true))

    try await applied(r, ShoppingTick.self, .init(line: "foil|item", planId: "plan-1", name: "Foil", amount: 1, unit: "item"))
    try await applied(r, ShoppingUntick.self, .init(line: "foil|item", planId: "plan-1", name: "Foil"))
    let waiting = try #require(try await shelves.doc(.mealPlans, id: "plan-1")?.ticks?["pending"]?.array).suffix(2).compactMap(\.object)
    #expect(waiting.map { $0["take"] } == [.bool(false), .bool(true)])
    #expect(waiting[0]["item"] == waiting[1]["item"])
}

@Test func ticksOfAnOlderPlanStartFreshButCarryPendingAndUnknownKeysSurvive() async throws {
    let stale = JSONObject([
        "v": .int(1), "planAt": .int(planAt - 1), "lines": .object(JSONObject(["x|g": .object(JSONObject(["item": .string("k9")]))])),
        "pending": .array([.object(JSONObject(["id": .string("p1"), "item": .string("k9"), "take": .bool(true), "name": .string("X"), "place": .string("fridge")]))]),
    ])
    let (_, r, shelves) = await setUp(docs: [plan(ticks: stale), item("k1", "Onion", 1, "item")])
    try await applied(r, ShoppingTick.self, .init(line: "onion|item", planId: "plan-1", name: "onion", amount: 1, unit: "item"))
    let t = try #require(try await shelves.doc(.mealPlans, id: "plan-1")?.ticks)
    #expect(t["planAt"] == .int(planAt))
    #expect(t["lines"]?.object?.keys.map { $0 } == ["onion|item"])
    #expect(t["pending"]?.array?.count == 1)

    var current = t
    current["later"] = .string("kept")
    let (_, r2, shelves2) = await setUp(docs: [plan(ticks: current), item("k1", "Onion", 1, "item")])
    try await applied(r2, ShoppingUntick.self, .init(line: "onion|item", planId: "plan-1", name: "onion"))
    #expect(try await shelves2.doc(.mealPlans, id: "plan-1")?.ticks?["later"] == .string("kept"))
}

@Test func aSecondTickOfTheSameLineIsRefused() async throws {
    let (_, r, _) = await setUp(docs: [plan(), item("k1", "Onion", 1, "item")])
    try await applied(r, ShoppingTick.self, .init(line: "onion|item", planId: "plan-1", name: "onion", amount: 1, unit: "item"))
    let again = try await r.run(ShoppingTick.self, .init(line: "onion|item", planId: "plan-1", name: "onion", amount: 1, unit: "item"), ctx: World.ctx())
    #expect(again.outcome == .refused([.already]))
}

@Test func linesAddedByHandAreAddedTickedAndRemoved() async throws {
    let (_, r, shelves) = await setUp(docs: [])
    try await applied(r, ShoppingAdd.self, .init(name: "  Bin   bags "))
    let doc = try #require(try await shelves.doc(.shopping, id: "u"))
    let line = try #require(ShoppingExtras.read(.object(doc.body))?.lines.first)
    #expect(line.name == "Bin bags")
    try await applied(r, ShoppingTick.self, .init(line: line.id))
    #expect(ShoppingExtras.read(.object(try #require(try await shelves.doc(.shopping, id: "u")).body))?.lines.first?.tickedAtMs != nil)
    try await applied(r, ShoppingUntick.self, .init(line: line.id))
    try await applied(r, ShoppingRemove.self, .init(id: line.id))
    #expect(ShoppingExtras.read(.object(try #require(try await shelves.doc(.shopping, id: "u")).body))?.lines.isEmpty == true)
    let gone = try await r.run(ShoppingRemove.self, .init(id: line.id), ctx: World.ctx())
    #expect(gone.outcome == .refused([.gone]))
}

@Test func aHouseholdsLinesLiveInItsShoppingSettings() async throws {
    let (_, r, shelves) = await setUp(.household(hid: "h", members: ["u", "p"]), docs: [])
    try await applied(r, ShoppingAdd.self, .init(name: "Foil", amount: 2, unit: "item"))
    #expect(try await shelves.doc(.shopping, id: "shopping")?.rev == 1)
}

@Test func aShopIsLoggedChangedAndDeletedKeepingKeysItDoesNotKnow() async throws {
    let old = ShelfDoc(
        shelf: .foodSpend, id: "s1",
        body: JSONObject(["v": .int(1), "at": .int(1), "total": .double(5), "currency": .string("EUR"), "shop": .string("Market"), "via": .string("typed")]),
        createdAtMs: 1)
    let (_, r, shelves) = await setUp(docs: [old])
    let at = World.now
    try await applied(r, SpendLog.self, .init(total: 42.184, at: at, from: "receipt"))
    let made = try #require(try await shelves.read(.foodSpend).first { $0.id != "s1" })
    let shop = try #require(FoodSpend.read(.object(made.body)))
    #expect(shop.total == 42.18 && shop.currency == "GBP" && shop.via == .receipt)

    let six = try await r.run(SpendLog.self, .init(id: "s1", total: 6), ctx: World.ctx(via: .coach))
    let changed = try #require(try await shelves.doc(.foodSpend, id: "s1"))
    #expect(changed.body["shop"] == .string("Market") && changed.body["currency"] == .string("EUR") && changed.body["total"] == .double(6))
    #expect(changed.body["at"] == .int(1))
    #expect(try await r.undo(try #require(six.undo), ctx: World.ctx()).outcome == .applied)
    #expect(try await shelves.doc(.foodSpend, id: "s1")?.body == old.body)

    #expect(try await r.run(SpendDelete.self, .init(id: "s1"), ctx: World.ctx()).outcome == .needsConfirm)
    let gone = try await r.run(SpendDelete.self, .init(id: "s1"), ctx: World.ctx(), confirmed: true)
    #expect(try await shelves.doc(.foodSpend, id: "s1") == nil)
    #expect(try await r.undo(try #require(gone.undo), ctx: World.ctx()).outcome == .applied)
    #expect(try await shelves.doc(.foodSpend, id: "s1")?.body == old.body)
    let future = try await r.run(SpendLog.self, .init(total: 1, at: at.addingTimeInterval(3600)), ctx: World.ctx())
    #expect(future.outcome == .refused([.future]))
}

@Test func aShopSearchEscapesWhatWouldEndTheQueryAndEveryShopHasOne() {
    #expect(Supermarket.tesco.search(" Salt & vinegar crisps/rings ")?.absoluteString == "https://www.tesco.com/shop/en-GB/search?query=Salt%20%26%20vinegar%20crisps%2Frings")
    #expect(Supermarket.asda.search("crème fraîche")?.absoluteString == "https://www.asda.com/groceries/search/cr%C3%A8me%20fra%C3%AEche")
    #expect(Supermarket.allCases.allSatisfy { $0.search("milk")?.host() != nil })
}
