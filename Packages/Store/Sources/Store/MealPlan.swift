import Foundation

// `mealPlans` (and `households/{hid}/mealPlans`), the stored form of lib/train/kitchen/meal_plan.dart
// (`MealPlan.fromJson`, every reader with `stored: true`). File envelope. A stored plan was checked when it was
// set, so any part out of bounds refuses the whole plan. The coach's action form (`you`, `partner`, `both`,
// `c1` to `c4`, `partnerKcal`) is not ported here.

public enum MealSlot: String, Sendable { case breakfast, lunch, dinner, snack }
public enum IngredientUnit: String, Sendable { case g, ml, item, tsp, tbsp }

public enum PlanBounds {
    public static let minKcal: Int64 = 1200
    public static let maxKcal: Int64 = 6000
    public static let why = 400
    public static let offTarget = 200
    public static let maxAvoid = 20
    public static let avoidMin = 2
    public static let avoidMax = 40
    public static let maxDays = 7
    public static let maxMeals = 8
    public static let maxServings: Int64 = 24
    public static let maxPortion = 12.0
    public static let maxMinutes: Int64 = 240
    public static let maxIngredients = 15
    public static let maxIngredientAmount = 5000.0
    public static let minSteps = 3
    public static let maxSteps = 6
    public static let step = 200
    public static let maxPrices = 60
    public static let maxPrice = 500.0
    public static let maxChildServings = 4.0
}

/// The plan's `_text`: trimmed (not collapsed), `min` to `max` UTF-16 units, no C0, DEL or C1 control.
func planText(_ v: JSONValue?, _ max: Int, min: Int = 1) -> String? {
    guard let s = v?.string else { return nil }
    let t = DartText.trim(s)
    let n = DartText.length(t)
    guard n >= min, n <= max, !hasC0C1(t) else { return nil }
    return t
}

/// `^[A-Z]{3}$`.
func isCurrencyCode(_ v: JSONValue?) -> Bool {
    guard let s = v?.string else { return false }
    let u = Array(s.utf16)
    return u.count == 3 && u.allSatisfy { $0 >= 0x41 && $0 <= 0x5A }
}

/// A uid as a stored plan holds one.
func isMemberKey(_ s: String?) -> Bool { s.map { !$0.isEmpty && DartText.length($0) <= 128 } ?? false }

func kcalReads(_ v: JSONValue?) -> Int64? {
    guard case .int(let n)? = v, n >= PlanBounds.minKcal, n <= PlanBounds.maxKcal else { return nil }
    return n
}

/// `servingsIn`: 0 to 12, in quarters.
func servingsIn(_ v: JSONValue?) -> Double? {
    guard let n = v?.number, n.isFinite, n >= 0, n <= PlanBounds.maxPortion else { return nil }
    return abs(n * 4 - (n * 4).rounded()) < 1e-9 ? n : nil
}

/// `^([01]\d|2[0-3]):[0-5]\d$`, ASCII digits only.
func isPlanTime(_ s: String) -> Bool { s.wholeMatch(of: /([01][0-9]|2[0-3]):[0-5][0-9]/) != nil }

public struct MealFigures: Equatable, Sendable {
    static let maxima: [(String, Double)] = [
        ("kcal", 2500), ("proteinG", 300), ("carbG", 500), ("fatG", 300), ("fibreG", 100),
    ]
    public var kcal: Double
    public var proteinG: Double
    public var carbG: Double
    public var fatG: Double
    public var fibreG: Double

    static func read(_ v: JSONValue?) -> MealFigures? {
        guard let o = v?.object else { return nil }
        var got = [Double]()
        for (key, max) in maxima {
            guard let n = o[key]?.number, n.isFinite, n >= 0, n <= max else { return nil }
            got.append(n)
        }
        guard o.keys.allSatisfy({ k in maxima.contains { $0.0 == k } }) else { return nil }
        return MealFigures(kcal: got[0], proteinG: got[1], carbG: got[2], fatG: got[3], fibreG: got[4])
    }

    var json: JSONObject {
        JSONObject([
            "kcal": .double(kcal), "proteinG": .double(proteinG), "carbG": .double(carbG), "fatG": .double(fatG),
            "fibreG": .double(fibreG),
        ])
    }
}

public struct Ingredient: Equatable, Sendable {
    public var name: String
    public var amount: Double
    public var unit: IngredientUnit

    static func read(_ v: JSONValue?) -> Ingredient? {
        guard let o = v?.object, let name = kitchenName(o["name"]),
            let amount = kitchenAmount(o["amount"], max: PlanBounds.maxIngredientAmount),
            let unit: IngredientUnit = Read.named(o["unit"]),
            o.keys.allSatisfy({ ["name", "amount", "unit"].contains($0) })
        else { return nil }
        return Ingredient(name: name, amount: amount, unit: unit)
    }

    var json: JSONObject { JSONObject(["name": .string(name), "amount": .double(amount), "unit": .string(unit.rawValue)]) }
}

/// The coach's estimate of what buying `name` for the week costs, in the plan's currency.
public struct PlanPrice: Equatable, Sendable {
    public var name: String
    public var price: Double

    static func read(_ v: JSONValue?) -> PlanPrice? {
        guard let o = v?.object, let name = kitchenName(o["name"]), let p = o["price"]?.number, p.isFinite, p >= 0,
            p <= PlanBounds.maxPrice, o.keys.allSatisfy({ $0 == "name" || $0 == "price" })
        else { return nil }
        return PlanPrice(name: name, price: p)
    }

    var json: JSONObject { JSONObject(["name": .string(name), "price": .double(price)]) }
}

/// A household plan's cooked mark: when, and which member.
public struct MealMade: Equatable, Sendable {
    public var atMs: Int64
    public var by: String

    static func read(_ v: JSONValue?) -> MealMade? {
        guard let o = v?.object, o.keys.allSatisfy({ $0 == "at" || $0 == "by" }), case .int(let at)? = o["at"],
            let by = o["by"]?.string, isMemberKey(by)
        else { return nil }
        return MealMade(atMs: at, by: by)
    }

    var json: JSONObject { JSONObject(["at": .int(atMs), "by": .string(by)]) }
}

public struct PlannedMeal: Equatable, Sendable {
    static let cookedKeys: Set<String> = [
        "slot", "time", "name", "servings", "per", "minutes", "ingredients", "steps", "portions", "cook", "children",
        "childOnly", "made",
    ]
    static let leftoverKeys: Set<String> = ["slot", "time", "name", "leftover", "portions", "children", "childOnly"]

    public var slot: MealSlot
    public var time: String?
    public var name: String
    /// Nil for a leftover, as are `per` and `minutes`.
    public var servings: Int64?
    public var per: MealFigures?
    public var minutes: Int64?
    public var ingredients: [Ingredient]
    public var steps: [String]
    /// The day it is eaten from, for a leftover.
    public var leftover: String?
    /// Uids, written sorted.
    public var cooks: [String]
    public var portions: [(uid: String, servings: Double)]
    public var made: MealMade?
    public var children: [(id: String, servings: Double)]
    public var childOnly: Bool

    public static func == (a: PlannedMeal, b: PlannedMeal) -> Bool { a.json == b.json }

    /// Stored portions: uid to servings; empty when absent, nil when out of bounds.
    static func portions(_ raw: JSONValue?) -> [(uid: String, servings: Double)]? {
        guard let raw = present(raw) else { return [] }
        guard let m = raw.object, !m.isEmpty else { return nil }
        var out = [(uid: String, servings: Double)]()
        for (k, v) in m {
            guard isMemberKey(k), let n = servingsIn(v) else { return nil }
            out.append((k, n))
        }
        return out
    }

    /// Stored children: document id to servings, above 0 to 4; empty when absent, nil when out of bounds.
    static func children(_ raw: JSONValue?) -> [(id: String, servings: Double)]? {
        guard let raw = present(raw) else { return [] }
        guard let m = raw.object, !m.isEmpty else { return nil }
        var out = [(id: String, servings: Double)]()
        for (k, v) in m {
            guard let n = servingsIn(v), n > 0, n <= PlanBounds.maxChildServings, isMemberKey(k) else { return nil }
            out.append((k, n))
        }
        return out
    }

    /// Stored cooks: 1 or 2 uids, a set.
    static func cooks(_ raw: JSONValue?) -> [String]? {
        guard let raw = present(raw) else { return [] }
        guard let list = raw.array, !list.isEmpty, list.count <= 2 else { return nil }
        var out = [String]()
        for x in list {
            guard let s = x.string, isMemberKey(s) else { return nil }
            if !out.contains(s) { out.append(s) }
        }
        return out
    }

    static func read(_ v: JSONValue?) -> PlannedMeal? {
        guard let o = v?.object, let slot: MealSlot = Read.named(o["slot"]), let name = kitchenName(o["name"])
        else { return nil }
        var time: String?
        if let raw = present(o["time"]) {
            guard let s = raw.string, isPlanTime(s) else { return nil }
            time = s
        }
        guard let portions = portions(o["portions"]), let children = children(o["children"]) else { return nil }
        if let raw = present(o["childOnly"]), raw != .bool(true) || children.isEmpty || present(o["portions"]) != nil {
            return nil
        }
        let childOnly = o["childOnly"] == .bool(true)
        if let raw = present(o["leftover"]) {
            guard let day = validDayKey(raw), o.keys.allSatisfy({ leftoverKeys.contains($0) }) else { return nil }
            return PlannedMeal(
                slot: slot, time: time, name: name, servings: nil, per: nil, minutes: nil, ingredients: [], steps: [],
                leftover: day, cooks: [], portions: portions, made: nil, children: children, childOnly: childOnly)
        }
        guard o.keys.allSatisfy({ cookedKeys.contains($0) }), let cooks = cooks(o["cook"]) else { return nil }
        let made = present(o["made"]).flatMap(MealMade.read)
        if present(o["made"]) != nil && made == nil { return nil }
        guard case .int(let servings)? = o["servings"], servings >= 1, servings <= PlanBounds.maxServings,
            case .int(let minutes)? = o["minutes"], minutes >= 0, minutes <= PlanBounds.maxMinutes,
            let per = MealFigures.read(o["per"]),
            let rawIngredients = o["ingredients"]?.array, !rawIngredients.isEmpty,
            rawIngredients.count <= PlanBounds.maxIngredients,
            let rawSteps = o["steps"]?.array, rawSteps.count >= PlanBounds.minSteps, rawSteps.count <= PlanBounds.maxSteps
        else { return nil }
        var ingredients = [Ingredient]()
        for x in rawIngredients {
            guard let i = Ingredient.read(x) else { return nil }
            ingredients.append(i)
        }
        var steps = [String]()
        for x in rawSteps {
            guard let s = planText(x, PlanBounds.step) else { return nil }
            steps.append(s)
        }
        return PlannedMeal(
            slot: slot, time: time, name: name, servings: servings, per: per, minutes: minutes, ingredients: ingredients,
            steps: steps, leftover: nil, cooks: cooks, portions: portions, made: made, children: children,
            childOnly: childOnly)
    }

    /// `PlannedMeal.toJson()` as stored.
    var json: JSONObject {
        var o = JSONObject(["slot": .string(slot.rawValue)])
        if let time { o["time"] = .string(time) }
        o["name"] = .string(name)
        if let leftover {
            o["leftover"] = .string(leftover)
        } else {
            o["servings"] = servings.map(JSONValue.int) ?? .null
            o["per"] = per.map { .object($0.json) } ?? .null
            o["minutes"] = minutes.map(JSONValue.int) ?? .null
            o["ingredients"] = .array(ingredients.map { .object($0.json) })
            o["steps"] = .array(steps.map(JSONValue.string))
        }
        if !cooks.isEmpty { o["cook"] = .array(cooks.sorted(by: dartLess).map(JSONValue.string)) }
        if !portions.isEmpty { o["portions"] = .object(JSONObject(entries: portions.map { ($0.uid, .double($0.servings)) })) }
        if let made { o["made"] = .object(made.json) }
        if !children.isEmpty { o["children"] = .object(JSONObject(entries: children.map { ($0.id, .double($0.servings)) })) }
        if childOnly { o["childOnly"] = .bool(true) }
        return o
    }
}

public struct PlanDay: Equatable, Sendable {
    public var day: String
    /// The day's own energy target, else the plan's.
    public var kcal: Int64?
    public var offTarget: String?
    public var meals: [PlannedMeal]

    static func read(_ v: JSONValue?) -> PlanDay? {
        guard let o = v?.object, let day = validDayKey(o["day"]) else { return nil }
        var kcal: Int64?
        if let raw = present(o["kcal"]) {
            guard let k = kcalReads(raw) else { return nil }
            kcal = k
        }
        var offTarget: String?
        if let raw = present(o["offTarget"]) {
            guard let t = planText(raw, PlanBounds.offTarget) else { return nil }
            offTarget = t
        }
        guard let rawMeals = o["meals"]?.array, !rawMeals.isEmpty, rawMeals.count <= PlanBounds.maxMeals,
            o.keys.allSatisfy({ ["day", "kcal", "offTarget", "meals"].contains($0) })
        else { return nil }
        var meals = [PlannedMeal]()
        for x in rawMeals {
            guard let m = PlannedMeal.read(x) else { return nil }
            meals.append(m)
        }
        return PlanDay(day: day, kcal: kcal, offTarget: offTarget, meals: meals)
    }

    var json: JSONObject {
        var o = JSONObject(["day": .string(day)])
        if let kcal { o["kcal"] = .int(kcal) }
        if let offTarget { o["offTarget"] = .string(offTarget) }
        o["meals"] = .array(meals.map { .object($0.json) })
        return o
    }
}

public struct MealPlan: Equatable, Sendable {
    /// The Monday, `yyyy-MM-dd`.
    public var weekStart: String
    public var kcal: Int64
    public var why: String?
    public var avoid: [String]
    public var days: [PlanDay]
    public var atMs: Int64
    /// A household plan's energy target per member uid, in stored order.
    public var kcals: [(uid: String, kcal: Int64)]
    public var prices: [PlanPrice]
    /// ISO 4217; nil whenever there are no prices.
    public var currency: String?

    public static func == (a: MealPlan, b: MealPlan) -> Bool { a.json == b.json }

    /// `MealPlan.fromJson`: nil when any part is out of bounds.
    public static func read(_ v: JSONValue) -> MealPlan? {
        guard let o = v.object, case .int(let at)? = o["at"] else { return nil }
        let currency = present(o["currency"])
        if currency != nil && !isCurrencyCode(currency) { return nil }
        guard let weekStart = validDayKey(o["weekStart"]), let kcal = kcalReads(o["kcal"]),
            let rawDays = o["days"]?.array, !rawDays.isEmpty, rawDays.count <= PlanBounds.maxDays
        else { return nil }
        var why: String?
        if let raw = present(o["why"]) {
            guard let t = planText(raw, PlanBounds.why) else { return nil }
            why = t
        }
        var avoid = [String]()
        if let raw = present(o["avoid"]) {
            guard let list = raw.array, !list.isEmpty, list.count <= PlanBounds.maxAvoid else { return nil }
            for x in list {
                guard let t = planText(x, PlanBounds.avoidMax, min: PlanBounds.avoidMin) else { return nil }
                avoid.append(t)
            }
        }
        var days = [PlanDay]()
        for x in rawDays {
            guard let d = PlanDay.read(x) else { return nil }
            days.append(d)
        }
        var kcals = [(uid: String, kcal: Int64)]()
        if let raw = present(o["kcals"]) {
            guard let m = raw.object, !m.isEmpty, m.count <= 2 else { return nil }
            for (k, v) in m {
                guard isMemberKey(k), let n = kcalReads(v) else { return nil }
                kcals.append((k, n))
            }
        }
        var prices = [PlanPrice]()
        if let raw = present(o["prices"]) {
            guard let list = raw.array, !list.isEmpty, list.count <= PlanBounds.maxPrices else { return nil }
            for x in list {
                guard let p = PlanPrice.read(x) else { return nil }
                prices.append(p)
            }
        }
        return MealPlan(
            weekStart: weekStart, kcal: kcal, why: why, avoid: avoid, days: days, atMs: at, kcals: kcals,
            prices: prices, currency: prices.isEmpty ? nil : currency?.string)
    }

    /// `MealPlan.toJson()` as stored.
    public var json: JSONObject {
        var o = JSONObject(["v": .int(1), "weekStart": .string(weekStart), "kcal": .int(kcal)])
        if let why { o["why"] = .string(why) }
        if !avoid.isEmpty { o["avoid"] = .array(avoid.map(JSONValue.string)) }
        if !kcals.isEmpty { o["kcals"] = .object(JSONObject(entries: kcals.map { ($0.uid, .int($0.kcal)) })) }
        o["days"] = .array(days.map { .object($0.json) })
        if !prices.isEmpty { o["prices"] = .array(prices.map { .object($0.json) }) }
        if let currency { o["currency"] = .string(currency) }
        o["at"] = .int(atMs)
        return o
    }
}
