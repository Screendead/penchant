import Foundation
import Store
import Testing

@testable import Engine

// fixtures/known-answers/36-shopping.json, made by the frozen app from shopping.dart, shopping_ticks.dart and
// receipt_reading.dart (README). The write side of a tick is checked in Packages/Store's ActionsTests.

private let shoppingFile: JSONObject? = {
    let url = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("fixtures/known-answers/36-shopping.json")
    return (try? Data(contentsOf: url)).flatMap { try? JSON.decode($0) }?.object
}()

private func part(_ name: String) -> [JSONObject] {
    (shoppingFile?["cases"]?.array ?? []).compactMap(\.object).filter { $0["part"]?.string == name }
}

private let gb = Locale(identifier: "en_GB")

private func entries(_ v: JSONValue?) throws -> [KitchenEntry] {
    try (v?.array ?? []).map { row in
        let o = try #require(row.object)
        let raw = try #require(o["item"]?.object)
        let item = try #require(KitchenItem.read(raw))
        return KitchenEntry(id: o["id"]!.string!, item: item, createdAtMs: o["createdAt"]?.int ?? 0)
    }
}

private func optional(_ v: Double?) -> JSONValue { v.map(JSONValue.double) ?? .null }
private func optional(_ s: String?) -> JSONValue { s.map(JSONValue.string) ?? .null }

private func lineJSON(_ l: ShoppingLine) -> JSONValue {
    .object(
        JSONObject(entries: [
            ("name", .string(l.name)), ("measure", .string(l.measure!.rawValue)), ("need", .double(l.need!)),
            ("have", .double(l.have)), ("held", optional(l.held)), ("price", optional(l.price)), ("key", .string(l.id)),
            ("toBuy", .double(l.toBuy)), ("tickAmount", optional(l.tickAmount)), ("buyWords", optional(l.buyWords(gb))),
            ("needWords", optional(l.needWords(gb))), ("haveWords", optional(l.haveWords(gb))),
            ("shareWords", .string(l.shareWords(gb))),
        ]))
}

@Test func shoppingListsMatchTheFrozenApp() throws {
    let rawPlan = try #require(shoppingFile?["plan"])
    let plan = try #require(MealPlan.read(rawPlan))
    let all = part("list")
    #expect(all.count == 6)
    for c in all {
        let name = c["name"]!.string!
        let today = try #require(DayKey(parsing: c["today"]!.string!))
        let kitchen = try entries(c["kitchen"])
        let ticks = c["ticks"].flatMap { $0.isNull ? nil : ShoppingTicks.read($0) }
        let list = ShoppingList.of(plan: plan, ticks: ticks, kitchen: kitchen, extras: nil, today: today, locale: gb)
        let want = try #require(c["list"]?.object)
        let got = JSONValue.object(
            JSONObject(entries: [
                ("buy", .array(list.buy.map(lineJSON))), ("check", .array(list.check.map(lineJSON))),
                ("covered", .int(Int64(list.covered))), ("from", .string(list.from!.text)), ("to", .string(list.to!.text)),
                ("currency", optional(list.currency)),
            ]))
        var trimmed = want
        for k in ["shareText", "shareTextTicked", "estimatedCost"] { trimmed[k] = nil }
        let d = numericDifference(got, .object(trimmed))
        #expect(d == nil, "\(name)\(d ?? "")")

        var unticked = list
        for i in unticked.buy.indices { unticked.buy[i].ticked = false }
        for i in unticked.check.indices { unticked.check[i].ticked = false }
        #expect(unticked.shareText(from: list.from!, locale: gb) == want["shareText"]?.string, "\(name): share")
        if let ticked = want["shareTextTicked"]?.string {
            #expect(list.shareText(from: list.from!, locale: gb) == ticked, "\(name): share, ticked")
        }
        if let pending = c["withPending"], let ticks {
            let got = ShopKitchen.withPending(kitchen, ticks.pending, atMs: 0).map(\.id)
            #expect(got == (try entries(pending)).map(\.id), "\(name): with pending")
            let before = ShopKitchen.beforeTicks(ShopKitchen.withPending(kitchen, ticks.pending, atMs: 0), ticks)
            let wantBefore = (c["beforeTicks"]?.array ?? []).compactMap { $0.object.flatMap(KitchenItem.read) }
            #expect(before.map(\.name) == wantBefore.map(\.name), "\(name): before ticks")
            #expect(before.map(\.amount) == wantBefore.map(\.amount), "\(name): before ticks, amounts")
        }
    }
}

@Test func amountWordsMatchTheFrozenApp() throws {
    let all = part("amount")
    #expect(all.count == 20)
    for c in all {
        let m = try #require(ShopMeasure(rawValue: c["measure"]!.string!))
        let v = try #require(c["value"]?.number)
        #expect(amountWords(v, m, locale: gb) == c["words"]?.string, "\(v) \(m)")
    }
}

@Test func untickingMatchesTheFrozenApp() throws {
    let kitchen = try entries(part("list").first?["kitchen"])
    for c in part("untick") {
        let item = try #require(kitchen.first { $0.id == c["item"]?.string }).item
        let tick = try #require(c["tick"]?.object)
        let (left, changed) = ShopKitchen.unticked(
            item, added: tick["added"]?.number, unit: tick["unit"]?.string.flatMap(KitchenUnit.init(rawValue:)))
        #expect(changed == (c["unchanged"] != .bool(true)), "\(c["name"]!.string!)")
        #expect(left?.json == c["left"]?.object.flatMap(KitchenItem.read)?.json, "\(c["name"]!.string!)")
    }
}

@Test func receiptsMatchTheFrozenApp() throws {
    let all = part("receipt")
    #expect(all.count == 10)
    for c in all {
        let r = ReceiptReading.read((c["lines"]?.array ?? []).compactMap(\.string))
        #expect(r.choices == (c["choices"]?.array ?? []).compactMap(\.number), "\(c["name"]!.string!)")
        #expect(r.proposed == c["proposed"]?.number, "\(c["name"]!.string!)")
    }
}

@Test func linesAddedByHandFollowThePlansLines() throws {
    let rawPlan = try #require(shoppingFile?["plan"])
    let plan = try #require(MealPlan.read(rawPlan))
    let extras = ShoppingExtras(lines: [
        ShoppingExtra(id: "a", name: "Bin bags", atMs: 1), ShoppingExtra(id: "b", name: "Milk", amount: 2, unit: .item, atMs: 2, tickedAtMs: 3),
    ])
    let list = ShoppingList.of(plan: plan, ticks: nil, kitchen: [], extras: extras, today: DayKey(parsing: "2026-12-16")!, locale: gb)
    #expect(list.buy.suffix(2).map(\.id) == ["a", "b"])
    #expect(list.buy.last!.ticked && list.buy.last!.byHand && list.buy.last!.tickAmount == nil)
    #expect(list.buy.last!.shareWords(gb) == "Milk, 2")
    #expect(!list.shareText(from: list.from!, locale: gb).contains("Milk, 2"))
    #expect(list.shareText(from: list.from!, locale: gb).contains("Bin bags"))
}

/// The frozen app counts a dinner already cooked, whose food has left the kitchen, and asks for it again.
@Test func aCookedMealNeedsNothingMore() throws {
    var raw = try #require(shoppingFile?["plan"]?.object)
    let monday = try #require(raw["weekStart"]?.string.flatMap { DayKey(parsing: $0) })
    func list() throws -> ShoppingList {
        ShoppingList.of(plan: try #require(MealPlan.read(.object(raw))), ticks: nil, kitchen: [], extras: nil, today: monday)
    }
    #expect(!(try list()).isEmpty)
    raw["days"] = .array(
        (raw["days"]?.array ?? []).compactMap(\.object).map { day in
            var day = day
            day["meals"] = .array(
                (day["meals"]?.array ?? []).compactMap(\.object).map { meal in
                    var meal = meal
                    if meal["leftover"] == nil { meal["made"] = .object(JSONObject(["at": .int(77), "by": .string("uid-1")])) }
                    return .object(meal)
                })
            return .object(day)
        })
    #expect((try list()).isEmpty)
}
