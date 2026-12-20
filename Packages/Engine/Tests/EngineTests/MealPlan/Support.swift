import Foundation
import Store

@testable import Engine

enum PlanFixtures {
    static func item(_ name: String, amount: Double? = nil, unit: String? = nil, place: String = "fridge", useBy: String? = nil) -> KitchenItem {
        var o = JSONObject(["v": .int(1), "name": .string(name), "place": .string(place), "at": .int(1), "via": .string("person")])
        if let amount { o["amount"] = .double(amount) }
        if let unit { o["unit"] = .string(unit) }
        if let useBy { o["useBy"] = .string(useBy) }
        return KitchenItem.read(o)!
    }

    static func entry(_ id: String, _ item: KitchenItem) -> KitchenEntry { KitchenEntry(id: id, item: item, createdAtMs: 1) }

    /// A week from Monday 7 December 2026 with a dinner on each named day, in the frozen app's stored shape.
    static func plan(dinners: [(day: String, name: String)], children: [String] = []) -> MealPlan {
        func meal(_ name: String) -> JSONValue {
            var o = JSONObject([
                "slot": .string("dinner"), "time": .string("19:00"), "name": .string(name), "servings": .int(2),
                "per": .object(JSONObject(["kcal": .int(600), "proteinG": .int(40), "carbG": .int(50), "fatG": .int(22), "fibreG": .int(8)])),
                "minutes": .int(30),
                "ingredients": .array([.object(JSONObject(["name": .string("salmon"), "amount": .int(300), "unit": .string("g")]))]),
                "steps": .array([.string("Heat the oven."), .string("Roast."), .string("Serve.")]),
            ])
            if !children.isEmpty {
                o["children"] = .object(JSONObject(entries: children.map { ($0, .double(0.5)) }))
            }
            return .object(o)
        }
        let days = dinners.map { d in
            JSONValue.object(JSONObject(["day": .string(d.day), "meals": .array([meal(d.name)])]))
        }
        let json = JSONObject(["v": .int(1), "weekStart": .string("2026-12-07"), "kcal": .int(2200), "days": .array(days), "at": .int(5)])
        return MealPlan.read(.object(json))!
    }
}
