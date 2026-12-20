import Foundation
import Store
import Testing

@testable import Actions

// fixtures/known-answers/31-foods.json, made by the frozen app (README, "Session engine and foods"): the saved
// foods' parts. The day's totals and the meal guide are checked in Packages/Engine.

private let foodCases: [JSONObject] = {
    let url = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("fixtures/known-answers/31-foods.json")
    guard let data = try? Data(contentsOf: url), let top = try? JSON.decode(data) else { return [] }
    return (top.object?["cases"]?.array ?? []).compactMap(\.object)
}()

private func part(_ name: String) -> [JSONObject] { foodCases.filter { $0["part"]?.string == name } }

private func numbers(_ v: JSONValue?) -> [String: Double] {
    var out = [String: Double]()
    for (k, x) in v?.object ?? JSONObject() { if let n = x.number { out[k] = n } }
    return out
}

@Test func savedFiguresPer100MatchTheFrozenApp() throws {
    let all = part("per100")
    #expect(all.count == 11)
    for c in all {
        let f = FoodFigures(unit: "g", basis: c["basis"]!.number!, nutrients: numbers(c["nutrients"]))
        #expect(f.per100 == numbers(c["per100"]), "\(c["name"]!.string!)")
    }
}

@Test func figureChecksMatchTheFrozenApp() throws {
    let all = part("check")
    #expect(all.count == 17)
    for c in all {
        let want: Actions.RefusalCode? =
            switch c["refusal"]?.string {
            case "nutrients": .amount
            case "energy": .changed
            default: nil
            }
        #expect(FoodRules.check(per100: numbers(c["per100"])) == want, "\(c["name"]!.string!)")
    }
}

@Test func savedFoodsListMatchesTheFrozenApp() throws {
    let all = part("lists")
    #expect(all.count == 8)
    func foods(_ v: JSONValue?) -> [CoachState.Food] {
        CoachState.read(.object(JSONObject(["foods": v ?? .array([])]))).foods
    }
    for c in all {
        let name = c["name"]!.string!
        let list = foods(c["foods"])
        #expect(list.count == c["foods"]!.array!.count, "\(name): every food reads")
        let got: [CoachState.Food]
        switch c["op"]!.string! {
        case "with":
            let food = try #require(foods(.array([c["food"]!])).first)
            got = FoodRules.with(food, in: list, replacing: c["replacing"]?.string)
        case "without":
            // `food.delete`'s removal.
            var s = CoachState()
            s.foods = list
            s.foods.removeAll { FoodRules.same($0.name, c["named"]!.string!) }
            got = s.foods
        default:
            #expect(c["op"]!.string! == "used", "\(name): op")
            got = FoodRules.used(c["named"]!.string!, in: list)
        }
        #expect(got.map(\.name) == c["kept"]!.array!.map { $0.string! }, "\(name)")
    }
}

@Test func amountsOfAFoodMatchTheFrozenApp() throws {
    let all = part("amounts")
    #expect(all.count == 21)
    for c in all {
        let name = c["name"]!.string!
        let food = try #require(
            CoachState.read(.object(JSONObject(["foods": .array([c["food"]!])]))).foods.first, "\(name): food")
        let unit = try #require(AmountUnit(rawValue: c["as"]!.string!), "\(name): unit")
        let amount = c["amount"]!.number!
        #expect(food.amountOf(amount, unit) == c["of"]?.number, "\(name): of")
        let want: [String: Double]? = c["nutrients"]?.object == nil ? nil : numbers(c["nutrients"])
        let got = food.nutrientsFor(amount, unit).map { n in
            Dictionary(uniqueKeysWithValues: n.values.map { ($0.key.rawValue, $0.value) })
        }
        #expect(got == want, "\(name): nutrients")
    }
}

// No vector holds a batch: a batch saved by its portions alone takes servings and packs, never g.
@Test func aBatchByPortionsTakesNoWeight() throws {
    let batch = JSONValue.object(JSONObject(["items": .array([]), "servings": .int(4)]))
    let o = JSONObject([
        "name": .string("Chilli"), "unit": .string("g"), "per100": .object(JSONObject(["kcal": .int(500)])),
        "serving": .int(100), "pack": .int(400), "source": .string("estimate"), "at": .int(1_767_614_400_000),
        "batch": batch,
    ])
    let food = try #require(CoachState.read(.object(JSONObject(["foods": .array([.object(o)])]))).foods.first)
    #expect(food.weightless)
    #expect(food.amountOf(250, .g) == nil)
    #expect(food.nutrientsFor(1.5, .serving)?.values[.kcal] == 750)
}
