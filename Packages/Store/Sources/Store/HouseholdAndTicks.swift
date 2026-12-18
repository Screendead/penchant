import Foundation

// A meal plan's `ticks` field (personal or household) and a member's household summary, ported from
// lib/train/kitchen/shopping_ticks.dart and lib/household/household_summary.dart. File envelopes.

public struct ShopTick: Equatable, Sendable {
    public var item: String
    /// With `unit`, or neither ("some").
    public var added: Double?
    public var unit: KitchenUnit?

    static func read(_ v: JSONValue) -> ShopTick? {
        guard let o = v.object, let item = o["item"]?.string, !item.isEmpty, DartText.length(item) <= 100 else { return nil }
        if (o["added"] ?? .null).isNull && (o["unit"] ?? .null).isNull { return ShopTick(item: item) }
        guard let added = kitchenAmount(o["added"]), let unit: KitchenUnit = Read.named(o["unit"]) else { return nil }
        return ShopTick(item: item, added: added, unit: unit)
    }

    var json: JSONObject {
        var o = JSONObject(["item": .string(item)])
        if let added { o["added"] = .double(added) }
        if let unit { o["unit"] = .string(unit.rawValue) }
        return o
    }
}

public struct PendingKitchen: Equatable, Sendable {
    public var id: String
    public var item: String
    public var take: Bool
    public var name: String
    public var place: KitchenPlace
    public var added: Double?
    public var unit: KitchenUnit?

    static func read(_ v: JSONValue) -> PendingKitchen? {
        guard let o = v.object, let id = o["id"]?.string, !id.isEmpty, DartText.length(id) <= 40,
            let item = o["item"]?.string, !item.isEmpty, DartText.length(item) <= 100, let take = o["take"]?.bool,
            let name = kitchenName(o["name"]), let place: KitchenPlace = Read.named(o["place"])
        else { return nil }
        let added = kitchenAmount(o["added"])
        let unit: KitchenUnit? = Read.named(o["unit"])
        let addedNull = (o["added"] ?? .null).isNull
        if addedNull != (o["unit"] ?? .null).isNull { return nil }
        if !addedNull && (added == nil || unit == nil) { return nil }
        return PendingKitchen(id: id, item: item, take: take, name: name, place: place, added: added, unit: unit)
    }

    var json: JSONObject {
        var o = JSONObject([
            "id": .string(id), "item": .string(item), "take": .bool(take), "name": .string(name), "place": .string(place.rawValue),
        ])
        if let added { o["added"] = .double(added) }
        if let unit { o["unit"] = .string(unit.rawValue) }
        return o
    }
}

/// The ticks of the plan set at `planAtMs`, by line key.
public struct ShoppingTicks: Equatable, Sendable {
    static let keys: Set<String> = ["v", "planAt", "lines", "pending"]
    public static let maxTicks = 400
    public static let maxPending = 200

    public var planAtMs: Int64
    public var lines: [(key: String, tick: ShopTick)]
    public var pending: [PendingKitchen]
    public var rest: JSONObject

    /// `ShoppingTicks.fromJson`: nil unless an object with an integer `planAt` and a `lines` object; a line that
    /// will not read is left out.
    public static func read(_ v: JSONValue) -> ShoppingTicks? {
        guard let o = v.object, case .int(let planAt)? = o["planAt"], let lines = o["lines"]?.object else { return nil }
        var read = [(key: String, tick: ShopTick)]()
        for (key, value) in lines {
            guard DartText.length(key) <= 80, let tick = ShopTick.read(value) else { continue }
            if read.count == maxTicks { break }
            if let i = read.firstIndex(where: { $0.key == key }) { read[i].tick = tick } else { read.append((key, tick)) }
        }
        let pending = (o["pending"]?.array ?? []).prefix(maxPending).compactMap(PendingKitchen.read)
        return ShoppingTicks(planAtMs: planAt, lines: read, pending: Array(pending), rest: unknownKeys(o, keys))
    }

    public var json: JSONObject {
        var o = JSONObject(["v": .int(1), "planAt": .int(planAtMs)])
        o["lines"] = .object(JSONObject(entries: lines.map { ($0.key, .object($0.tick.json)) }))
        if !pending.isEmpty { o["pending"] = .array(pending.map { .object($0.json) }) }
        return o
    }

    public static func == (a: ShoppingTicks, b: ShoppingTicks) -> Bool {
        a.json == b.json && a.rest == b.rest
    }
}

// MARK: Household summary

enum SummaryText {
    /// `_text`: collapsed, no C0 or C1 control, cut to `max` UTF-16 units and trimmed again.
    static func read(_ v: JSONValue?, _ max: Int) -> String? {
        guard let s = v?.string else { return nil }
        let t = DartText.collapse(s)
        guard !t.isEmpty, !t.unicodeScalars.contains(where: { $0.value < 0x20 || (0x7F...0x9F).contains($0.value) })
        else { return nil }
        return DartText.length(t) <= max ? t : DartText.trim(DartText.prefix(t, max))
    }
}

public struct MealTargets: Equatable, Sendable {
    public var proteinLowG, proteinAimLowG, proteinAimHighG, fatLowG, fatHighG: Int64
    public var meals: Int64?

    public static func read(_ v: JSONValue?) -> MealTargets? {
        guard let o = v?.object else { return nil }
        func g(_ k: String) -> Int64? { CoachRead.int(o[k], 0, 1000) }
        guard let a = g("proteinLowG"), let b = g("proteinAimLowG"), let c = g("proteinAimHighG"), let d = g("fatLowG"),
            let e = g("fatHighG")
        else { return nil }
        return MealTargets(
            proteinLowG: a, proteinAimLowG: b, proteinAimHighG: c, fatLowG: d, fatHighG: e, meals: CoachRead.int(o["meals"], 1, 8))
    }

    public var json: JSONObject {
        var o = JSONObject([
            "proteinLowG": .int(proteinLowG), "proteinAimLowG": .int(proteinAimLowG), "proteinAimHighG": .int(proteinAimHighG),
            "fatLowG": .int(fatLowG), "fatHighG": .int(fatHighG),
        ])
        if let meals { o["meals"] = .int(meals) }
        return o
    }
}

public struct SummaryDiet: Equatable, Sendable {
    public var way, pattern: String?
    public var meals: Int64?
    public var avoid: String?
    public var dairyFree: Bool

    static func read(_ v: JSONValue?) -> SummaryDiet? {
        guard let o = v?.object else { return nil }
        return SummaryDiet(
            way: SummaryText.read(o["way"], 40), pattern: SummaryText.read(o["pattern"], 80),
            meals: CoachRead.int(o["meals"], 1, 8), avoid: SummaryText.read(o["avoid"], 300), dairyFree: o["dairyFree"] == .bool(true))
    }

    var json: JSONObject {
        var o = JSONObject()
        if let way { o["way"] = .string(way) }
        if let pattern { o["pattern"] = .string(pattern) }
        if let meals { o["meals"] = .int(meals) }
        if let avoid { o["avoid"] = .string(avoid) }
        if dairyFree { o["dairyFree"] = .bool(true) }
        return o
    }
}

public struct SummaryTargets: Equatable, Sendable {
    public var targets: MealTargets
    public var kcal: Int64?

    static func read(_ v: JSONValue?) -> SummaryTargets? {
        guard let t = MealTargets.read(v), let o = v?.object else { return nil }
        return SummaryTargets(targets: t, kcal: CoachRead.int(o["kcal"], 1200, 6000))
    }

    var json: JSONObject {
        var o = targets.json
        if let kcal { o["kcal"] = .int(kcal) }
        return o
    }
}

public struct SummaryCooking: Equatable, Sendable {
    public var share: Int64?
    public var skill, weekday, weekend: String?
    public var kit: [String]
    public var leftovers: String?

    static func read(_ v: JSONValue?) -> SummaryCooking? {
        guard let o = v?.object else { return nil }
        return SummaryCooking(
            share: CoachRead.int(o["share"], 1, 5), skill: SummaryText.read(o["skill"], 80),
            weekday: SummaryText.read(o["weekday"], 40), weekend: SummaryText.read(o["weekend"], 40),
            kit: (o["kit"]?.array ?? []).prefix(8).compactMap { SummaryText.read($0, 40) },
            leftovers: SummaryText.read(o["leftovers"], 80))
    }

    var json: JSONObject {
        var o = JSONObject()
        if let share { o["share"] = .int(share) }
        if let skill { o["skill"] = .string(skill) }
        if let weekday { o["weekday"] = .string(weekday) }
        if let weekend { o["weekend"] = .string(weekend) }
        if !kit.isEmpty { o["kit"] = .array(kit.map(JSONValue.string)) }
        if let leftovers { o["leftovers"] = .string(leftovers) }
        return o
    }
}

/// What a member took from the shared kitchen.
public struct KitchenTaken: Equatable, Sendable {
    public var item: String
    public var name: String
    public var amount: Double?
    public var unit: KitchenUnit?
    public var dish: String?
    public var atMs: Int64

    static func read(_ v: JSONValue) -> KitchenTaken? {
        guard let o = v.object, let item = o["item"]?.string, !item.isEmpty, DartText.length(item) <= 128,
            let name = kitchenName(o["name"]), case .int(let at)? = o["at"]
        else { return nil }
        let amount = kitchenAmount(o["amount"])
        let unit: KitchenUnit? = Read.named(o["unit"])
        if amount != nil && unit == nil { return nil }
        return KitchenTaken(
            item: item, name: name, amount: amount, unit: amount == nil ? nil : unit, dish: SummaryText.read(o["dish"], 60),
            atMs: at)
    }

    var json: JSONObject {
        var o = JSONObject(["item": .string(item), "name": .string(name)])
        if let amount { o["amount"] = .double(amount) }
        if let unit { o["unit"] = .string(unit.rawValue) }
        if let dish { o["dish"] = .string(dish) }
        o["at"] = .int(atMs)
        return o
    }
}

/// `households/{hid}/summaries/{uid}`.
public struct HouseholdSummary: Equatable, Sendable {
    static let keys: Set<String> = ["v", "name", "diet", "targets", "cooking", "uses", "words", "at"]

    /// The day it was made, `yyyy-MM-dd`.
    public var at: String
    public var name: String?
    public var diet: SummaryDiet?
    public var targets: SummaryTargets?
    public var cooking: SummaryCooking?
    public var uses: [KitchenTaken]
    public var words: Int64
    public var rest: JSONObject

    /// `HouseholdSummary.fromJson`: nil unless an object with a real day in `at`.
    public static func read(_ v: JSONValue) -> HouseholdSummary? {
        guard let o = v.object, let at = validDayKey(o["at"]) else { return nil }
        return HouseholdSummary(
            at: at, name: SummaryText.read(o["name"], 40), diet: SummaryDiet.read(o["diet"]),
            targets: SummaryTargets.read(o["targets"]), cooking: SummaryCooking.read(o["cooking"]),
            uses: (o["uses"]?.array ?? []).prefix(16).compactMap(KitchenTaken.read),
            words: CoachRead.int(o["words"], 0, 100) ?? 0, rest: unknownKeys(o, keys))
    }

    public var json: JSONObject {
        var o = JSONObject(["v": .int(1)])
        if let name { o["name"] = .string(name) }
        if let diet { o["diet"] = .object(diet.json) }
        if let targets { o["targets"] = .object(targets.json) }
        if let cooking { o["cooking"] = .object(cooking.json) }
        if !uses.isEmpty { o["uses"] = .array(uses.map { .object($0.json) }) }
        o["words"] = .int(words)
        o["at"] = .string(at)
        return o
    }
}
