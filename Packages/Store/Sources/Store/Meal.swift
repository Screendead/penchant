import Foundation

// `meals`, ported from lib/train/food/meal.dart, nutrients.dart and counts.dart. File envelope under the journal key.

/// `numberOut`: a whole double written as an integer.
func numberOut(_ v: Double) -> JSONValue {
    v == v.rounded() && abs(v) < 9.2e18 ? .int(Int64(v)) : .double(v)
}

public enum Nutrient: String, CaseIterable, Sendable {
    case kcal, proteinG, carbG, sugarG, fatG, satFatG, monoFatG, polyFatG, transFatG, omega3G, fibreG, saltG, alcoholG
    case cholesterolMg, caffeineMg, vitAUg, vitCMg, vitDUg, vitEMg, vitKUg, b1Mg, b2Mg, b3Mg, b5Mg, b6Mg, b7Ug, folateUg
    case b12Ug, calciumMg, ironMg, magnesiumMg, phosphorusMg, potassiumMg, zincMg, copperMg, manganeseMg, seleniumUg
    case iodineUg, chlorideMg, cholineMg, creatineG
}

/// Amounts of nutrients; one that is absent is not known, never 0.
public struct Nutrients: Equatable, Sendable {
    public var values: [Nutrient: Double]

    public init(values: [Nutrient: Double] = [:]) { self.values = values }

    /// nutrients.dart `figure`, `double.parse(v.toStringAsPrecision(5))`: five significant figures, an exact tie
    /// rounded away from zero, where `%.5g` would round it to even (10.0625 is 10.063, not 10.062).
    public static func figure(_ v: Double) -> Double {
        guard v.isFinite, v != 0 else { return v }
        // 61 significant digits hold every exact tie at the fifth.
        let text = String(format: "%.60e", abs(v))
        guard let e = text.firstIndex(of: "e"), let exponent = Int(text[text.index(after: e)...]) else { return v }
        let digits = text[..<e].filter(\.isNumber).map { Int(String($0))! }
        var kept = Array(digits.prefix(5))
        var shift = exponent
        if digits[5] >= 5 {
            var i = 4
            while i >= 0 {
                kept[i] += 1
                if kept[i] < 10 { break }
                kept[i] = 0
                i -= 1
            }
            if i < 0 {
                kept = [1, 0, 0, 0, 0]
                shift += 1
            }
        }
        let mantissa = "\(kept[0]).\(kept[1...].map(String.init).joined())"
        return (v < 0 ? -1 : 1) * (Double("\(mantissa)e\(shift)") ?? abs(v))
    }

    /// nutrients.dart `scaled`: each amount times `by`, to five significant figures.
    public func scaled(_ by: Double) -> Nutrients {
        Nutrients(values: values.mapValues { Nutrients.figure($0 * by) })
    }

    /// `Nutrients.fromJson`: whatever will not read is not known.
    static func read(_ v: JSONValue?) -> Nutrients {
        let m = CoachRead.map(v)
        var out = [Nutrient: Double]()
        for n in Nutrient.allCases {
            if let x = m[n.rawValue]?.number, x.isFinite, x >= 0 { out[n] = x }
        }
        return Nutrients(values: out)
    }

    var json: JSONObject {
        JSONObject(entries: Nutrient.allCases.compactMap { n in values[n].map { (n.rawValue, numberOut($0)) } })
    }
}

/// counts.dart's `_count`: above 0 to 100000, kept as `countOf`.
func countIn(_ v: JSONValue?) -> Double? {
    guard let a = v?.number, a.isFinite, a > 0, a <= 100_000 else { return nil }
    return ItemCount.kept(a)
}

public enum AmountUnit: String, Sendable { case g, ml, serving, pack }

/// What an eaten item counted as on a habit's entry.
public struct ItemCount: Equatable, Sendable {
    public var habit: String
    public var amount: Double
    public var entry: String

    public init(habit: String, amount: Double, entry: String) {
        self.habit = habit
        self.amount = amount
        self.entry = entry
    }

    /// counts.dart's `countOf`: a count as it is stored, to two places and at least 0.01.
    public static func kept(_ v: Double) -> Double { min(max((v * 100).rounded() / 100, 0.01), 100_000) }

    static func read(_ v: JSONValue) -> ItemCount? {
        let m = CoachRead.map(v)
        guard let habit = CoachRead.text(m["habit"], 128), let amount = countIn(m["amount"]),
            let entry = CoachRead.text(m["entry"], 200)
        else { return nil }
        return ItemCount(habit: habit, amount: amount, entry: entry)
    }

    public var json: JSONObject { JSONObject(["habit": .string(habit), "amount": numberOut(amount), "entry": .string(entry)]) }
}

public struct MealItem: Equatable, Sendable {
    public var name: String
    /// From a saved food (`food: true`).
    public var saved: Bool
    public var amount: Double
    public var unit: AmountUnit
    public var est: Bool
    public var nutrients: Nutrients
    public var counts: [ItemCount]?
    public var guess: Bool

    package init(
        name: String, saved: Bool, amount: Double, unit: AmountUnit, est: Bool, nutrients: Nutrients, counts: [ItemCount]? = nil,
        guess: Bool = false
    ) {
        self.name = name
        self.saved = saved
        self.amount = amount
        self.unit = unit
        self.est = est
        self.nutrients = nutrients
        self.counts = counts
        self.guess = guess
    }

    static func read(_ v: JSONValue) -> MealItem? {
        let m = CoachRead.map(v)
        guard let name = CoachRead.text(m["name"], 60), let amount = m["amount"]?.number, amount.isFinite, amount > 0,
            amount <= 5000, let unit: AmountUnit = CoachRead.named(m["unit"])
        else { return nil }
        return MealItem(
            name: name, saved: m["food"] == .bool(true), amount: amount, unit: unit, est: m["est"] != .bool(false),
            nutrients: Nutrients.read(m["nutrients"]),
            counts: m["counts"]?.array != nil ? CoachRead.listOf(m["counts"], max: 12, ItemCount.read) : nil,
            guess: m["guess"] == .bool(true))
    }

    package var json: JSONObject {
        var o = JSONObject(["name": .string(name)])
        if saved { o["food"] = .bool(true) }
        o["amount"] = numberOut(amount)
        o["unit"] = .string(unit.rawValue)
        o["est"] = .bool(est)
        o["nutrients"] = .object(nutrients.json)
        if let counts { o["counts"] = .array(counts.map { .object($0.json) }) }
        if guess { o["guess"] = .bool(true) }
        return o
    }
}

public enum MealVia: String, Sendable { case tap, food }

public struct Meal: Equatable, Sendable {
    static let keys: Set<String> = ["v", "day", "time", "text", "items", "at", "via"]

    public var day: String
    /// `HH:mm`, when given.
    public var time: String?
    public var text: String
    public var items: [MealItem]
    public var atMs: Int64
    public var via: MealVia?
    public var rest: JSONObject

    package init(day: String, time: String?, text: String, items: [MealItem], atMs: Int64, via: MealVia?) {
        self.day = day
        self.time = time
        self.text = text
        self.items = items
        self.atMs = atMs
        self.via = via
        rest = JSONObject()
    }

    /// A tap that is said to have had no food, which nothing shows.
    public var settled: Bool { via == .tap && items.isEmpty }

    /// `MealEntry.fromJson`: nil without a real day, text and time written.
    public static func read(_ v: JSONValue) -> Meal? {
        let m = CoachRead.map(v)
        guard let day = CoachRead.day(m["day"]), let text = CoachRead.text(m["text"], 300), let at = CoachRead.instant(m["at"])
        else { return nil }
        let time = m["time"]?.string.flatMap { $0.wholeMatch(of: /([01][0-9]|2[0-3]):[0-5][0-9]/) != nil ? $0 : nil }
        var meal = Meal(
            day: day, time: time, text: text, items: CoachRead.listOf(m["items"], max: 12, MealItem.read), atMs: at, via: CoachRead.named(m["via"]))
        meal.rest = unknownKeys(m, keys)
        return meal
    }

    public var json: JSONObject {
        var o = JSONObject(["v": .int(1), "day": .string(day)])
        if let time { o["time"] = .string(time) }
        o["text"] = .string(text)
        o["items"] = .array(items.map { .object($0.json) })
        o["at"] = .int(atMs)
        if let via { o["via"] = .string(via.rawValue) }
        return o
    }
}
