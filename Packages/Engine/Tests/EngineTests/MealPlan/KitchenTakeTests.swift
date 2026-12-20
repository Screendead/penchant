import Foundation
import Store
import Testing

@testable import Engine

// fixtures/known-answers/37-kitchen-take.json, made by the frozen app's kitchen_take.dart and tonight.dart.

private let kitchenCases: [JSONObject] = ((try? TrainingVectors.load("37-kitchen-take")) ?? []).compactMap(\.object)

private func kitchenPart(_ name: String) -> [JSONObject] { kitchenCases.filter { $0["part"]?.string == name } }

private func held(_ v: JSONValue) throws -> KitchenEntry {
    let o = try #require(v.object)
    return KitchenEntry(
        id: o["id"]!.string!, item: try #require(KitchenItem.read(o["item"]!.object!)), createdAtMs: o["createdAt"]!.int!)
}

/// The vector's meal inside a stored plan, with the fields the stored shape needs and the vector leaves out.
private func meal(_ v: JSONValue) throws -> PlannedMeal {
    var o = try #require(v.object)
    o["slot"] = .string("dinner")
    if o["leftover"] == nil {
        o["per"] = .object(JSONObject(["kcal": .int(500), "proteinG": .int(30), "carbG": .int(40), "fatG": .int(20), "fibreG": .int(5)]))
        o["minutes"] = .int(20)
        o["steps"] = .array([.string("Heat."), .string("Cook."), .string("Serve.")])
    } else {
        o["ingredients"] = nil
        o["servings"] = nil
    }
    let plan = JSONObject([
        "v": .int(1), "weekStart": .string("2026-01-05"), "kcal": .int(2000), "at": .int(1),
        "days": .array([.object(JSONObject(["day": .string("2026-01-08"), "meals": .array([.object(o)])]))]),
    ])
    return try #require(MealPlan.read(.object(plan))?.days.first?.meals.first, "meal")
}

@Suite struct KitchenTakeTests {
    @Test func takeFromMatchesTheFrozenApp() throws {
        let all = kitchenPart("takeFrom")
        #expect(all.count == 6)
        for c in all {
            let name = c["name"]!.string!
            let item = try #require(KitchenItem.read(c["item"]!.object!))
            let via: KitchenVia = c["via"]!.string == "person" ? .person : .coach
            let got = KitchenTake.takeFrom(item, take: c["take"]?.number, atMs: c["at"]!.int!, via: via)
            #expect(got?.json == c["result"]?.object, "\(name)")
        }
    }

    @Test func recipeTakesMatchTheFrozenApp() throws {
        let all = kitchenPart("recipeTakes")
        #expect(all.count == 6)
        for c in all {
            let name = c["name"]!.string!
            let kitchen = try c["kitchen"]!.array!.map(held)
            let r = KitchenTake.recipeTakes(try meal(c["meal"]!), kitchen: kitchen, maxItems: c["maxItems"]?.int.map(Int.init))
            let uses = JSONValue.array(r.uses.map { .object(JSONObject(["id": .string($0.id), "amount": .double($0.amount)])) })
            #expect(numericDifference(uses, c["uses"]!) == nil, "\(name): uses \(uses)")
            let gaps = JSONValue.array(
                r.gaps.map { g in
                    .object(
                        JSONObject([
                            "name": .string(g.name), "kind": .string(g.kind.rawValue), "measure": .string(g.measure.rawValue),
                            "need": .double(g.need), "have": .double(g.have),
                        ]))
                })
            #expect(numericDifference(gaps, c["gaps"]!) == nil, "\(name): gaps \(gaps)")
        }
    }

    @Test func putBackMatchesTheFrozenApp() throws {
        let all = kitchenPart("putBack")
        #expect(all.count == 6)
        for c in all {
            let name = c["name"]!.string!
            let before = try #require(KitchenItem.read(c["before"]!.object!))
            let now = c["now"]?.object.flatMap(KitchenItem.read)
            let took = KitchenTake.Took(id: "k1", before: before, createdAtMs: 0, amount: c["amount"]!.number!)
            #expect(KitchenTake.putBack(now, took, atMs: c["at"]!.int!)?.json == c["result"]?.object, "\(name)")
        }
    }

    @Test func useFirstMatchesTheFrozenApp() throws {
        let all = kitchenPart("useFirst")
        #expect(all.count == 2)
        for c in all {
            let kitchen = try c["kitchen"]!.array!.map(held)
            let today = try #require(DayKey(parsing: c["today"]!.string!))
            #expect(KitchenTake.useFirst(kitchen, today: today).map(\.item.name) == c["useFirst"]!.array!.map { $0.string! })
        }
    }

    /// The plan's fix, which the frozen app does not have: a breakfast made for four and eaten two a day takes half.
    @Test func aTwoDayBreakfastTakesTodaysShare() throws {
        let porridge = try meal(
            .object(
                JSONObject([
                    "name": .string("Porridge"), "servings": .int(4),
                    "ingredients": .array([
                        .object(JSONObject(["name": .string("Oats"), "amount": .int(320), "unit": .string("g")])),
                        .object(JSONObject(["name": .string("Milk"), "amount": .int(1), "unit": .string("tbsp")])),
                    ]),
                ])))
        let kitchen = [PlanFixtures.entry("o", PlanFixtures.item("oats", amount: 500, unit: "g"))]
        let today = KitchenTake.recipeTakes(porridge, kitchen: kitchen, servings: 2)
        #expect(today.uses.map(\.amount) == [160])
        #expect(today.gaps.isEmpty)
        #expect(KitchenTake.recipeTakes(porridge, kitchen: kitchen, servings: 9).uses.map(\.amount) == [320])
        #expect(KitchenTake.recipeTakes(porridge, kitchen: kitchen).uses.map(\.amount) == [320])
    }
}
