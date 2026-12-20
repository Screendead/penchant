import Foundation
import Store

/// The shelves the `mealWeek` seeds hold, in the frozen app's stored shapes: this week's dinners from Monday (the
/// first three cooked), a kitchen, a child on a milk ladder, two shops and one hand-added shopping line.
enum MealWeekSeed {
    static let hid = "preview-household"
    static let partner = "preview-partner"
    static let child = "preview-child"
    static let dinners = [
        "Chilli with rice", "Chicken and leek pie", "Lentil dal", "Salmon traybake", "Mushroom risotto", "Fish tacos", "Roast chicken",
    ]

    static func monday(_ today: DayKey) -> DayKey { today.adding(days: -today.weekdayIndex) }

    static func planID(_ home: ShelfHome, today: DayKey) -> String { home.shared ? monday(today).text : "preview-plan" }

    static func docs(home: ShelfHome, today: DayKey, now: Date) -> [ShelfDoc] {
        let ms = Int64(now.timeIntervalSince1970 * 1000)
        let uid = PreviewJournal.uid
        let monday = monday(today)
        var out: [ShelfDoc] = []
        func add(_ shelf: FoodShelf, _ id: String, _ body: JSONObject, ticks: JSONObject? = nil) {
            out.append(ShelfDoc(shelf: shelf, id: id, body: body, rev: home.shared ? 1 : nil, createdAtMs: ms, ticks: ticks))
        }

        let kitchen: [(String, String, Double?, String?, Int?)] = [
            ("Salmon fillets", "fridge", 2, "item", 0), ("Spinach", "fridge", 200, "g", 1), ("Oat milk", "fridge", 1000, "ml", nil),
            ("Basmati rice", "cupboard", 1000, "g", nil), ("Tinned tomatoes", "cupboard", 3, "item", nil),
            ("Peas", "freezer", 500, "g", nil),
        ]
        for (i, (name, place, amount, unit, useBy)) in kitchen.enumerated() {
            var o = JSONObject(["v": .int(1), "name": .string(name), "place": .string(place)])
            if let amount, let unit {
                o["amount"] = .double(amount)
                o["unit"] = .string(unit)
            }
            if let useBy { o["useBy"] = .string(today.adding(days: useBy).text) }
            o["at"] = .int(ms - Int64(i) * 3_600_000)
            o["via"] = .string("person")
            add(.kitchenItems, "preview-item-\(i)", o)
        }

        let days: [JSONValue] = dinners.enumerated().map { i, name in
            let day = monday.adding(days: i)
            var meal = JSONObject([
                "slot": .string("dinner"), "time": .string("19:00"), "name": .string(name), "servings": .int(home.shared ? 3 : 2),
                "per": .object(JSONObject(["kcal": .int(620), "proteinG": .int(42), "carbG": .int(55), "fatG": .int(22), "fibreG": .int(9)])),
                "minutes": .int(i % 2 == 0 ? 30 : 45),
                "ingredients": .array([
                    .object(JSONObject(["name": .string(i == 3 ? "salmon fillets" : "onion"), "amount": .int(2), "unit": .string("item")])),
                    .object(JSONObject(["name": .string("spinach"), "amount": .int(150), "unit": .string("g")])),
                    .object(JSONObject(["name": .string("olive oil"), "amount": .int(1), "unit": .string("tbsp")])),
                ]),
                "steps": .array([.string("Heat the oven to 200°C."), .string("Cook for 20 minutes."), .string("Serve.")]),
            ])
            if home.shared {
                meal["cook"] = .array([.string(i % 2 == 0 ? uid : partner)])
                meal["portions"] = .object(JSONObject(entries: [(uid, .double(1.25)), (partner, .double(1))]))
            }
            if day < today { meal["made"] = .object(JSONObject(["at": .int(ms - Int64(today.days(to: day) * -86_400_000)), "by": .string(uid)])) }
            if home.shared { meal["children"] = .object(JSONObject(entries: [(child, .double(0.5))])) }
            return .object(JSONObject(["day": .string(day.text), "meals": .array([.object(meal)])]))
        }
        var plan = JSONObject(["v": .int(1), "weekStart": .string(monday.text), "kcal": .int(2200), "days": .array(days), "at": .int(ms - 3 * 86_400_000)])
        if home.shared { plan["kcals"] = .object(JSONObject(entries: [(uid, .int(2200)), (partner, .int(1900))])) }
        let planID = planID(home, today: today)
        add(.mealPlans, planID, plan)

        add(
            .dependents, child,
            JSONObject([
                "v": .int(1), "name": .string("Sam"), "born": .string("2023-03-14"),
                "allergies": .array([.object(JSONObject(["name": .string("milk"), "kind": .string("non_ige")]))]),
                "mayContain": .string("avoid"), "ladder": .object(JSONObject(["step": .int(2), "at": .string("2026-11-02"), "by": .string("dietitian")])),
                "eats": .bool(true), "snacks": .int(2), "nameToCoach": .bool(false), "at": .int(ms - 30 * 86_400_000),
            ]))

        if case .own = home {
            for (i, total) in [42.18, 17.5].enumerated() {
                add(
                    .foodSpend, "preview-shop-\(i)",
                    JSONObject([
                        "v": .int(1), "at": .int(ms - Int64(i + 1) * 86_400_000), "total": .double(total), "currency": .string("GBP"),
                        "via": .string(i == 0 ? "receipt" : "typed"),
                    ]))
            }
        }
        add(.shopping, home.shared ? "shopping" : uid, ShoppingExtras(lines: [ShoppingExtra(id: "l1", name: "Bin bags", atMs: ms)]).json)
        if home.shared { add(.dinner, "dinner", DinnerSettings(minute: 19 * 60).json) }

        var extra = MealExtra()
        extra.tags = ["Milk-free", "30 min", "Uses spinach"]
        extra.grams = 1030
        extra.per100 = JSONObject(["kcal": .double(118), "proteinG": .double(8.2), "carbG": .double(12.5), "fatG": .double(3.9)])
        extra.basis = .calculated
        extra.portions = home.shared ? [(uid, 450), (partner, 380), (child, 200)] : [(uid, 450)]
        extra.prepStart = "18:30"
        extra.prepMinutes = 30
        extra.milkForm = "free"
        let tonight = PlannedMealRef(week: monday.text, day: today.text, slot: .dinner, name: dinners[min(today.weekdayIndex, 6)])
        add(.mealExtras, planID, MealExtras(meals: [(tonight.id, extra)]).json)
        return out
    }
}
