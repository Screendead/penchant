import Foundation

// `foodSpend` and its figures, ported from lib/train/food/spend/food_spend.dart; the weekly food budget and the
// buying level from lib/train/kitchen/food_budget.dart, which the training profile carries in `rest`.

public enum SpendVia: String, Sendable { case typed, receipt }

/// A food shop's total. File envelope under the journal key.
public struct FoodSpend: Equatable, Sendable {
    public static let minTotal = 0.01
    public static let maxTotal = 10_000.0
    public static let maxShop = 60
    public static let maxNote = 200

    public var atMs: Int64
    public var total: Double
    /// ISO 4217.
    public var currency: String
    public var shop: String?
    public var note: String?
    public var via: SpendVia

    /// `boundedTotal`: to two places, then nil outside 0.01 to 10000.
    public static func boundedTotal(_ v: JSONValue?) -> Double? {
        guard let n = v?.number, n.isFinite else { return nil }
        let r = (n * 100).rounded() / 100
        return r >= minTotal && r <= maxTotal ? r : nil
    }

    /// Trimmed, absent when empty, cut to `max` UTF-16 units; never refused.
    static func text(_ v: JSONValue?, _ max: Int) -> String? {
        guard let s = v?.string else { return nil }
        let t = DartText.trim(s)
        if t.isEmpty { return nil }
        return DartText.length(t) <= max ? t : DartText.prefix(t, max)
    }

    /// `FoodSpend.fromJson`: nil without an integer time, a total in bounds and a currency code.
    public static func read(_ v: JSONValue) -> FoodSpend? {
        guard let o = v.object, case .int(let at)? = o["at"], let total = boundedTotal(o["total"]),
            isCurrencyCode(o["currency"]), let currency = o["currency"]?.string
        else { return nil }
        return FoodSpend(
            atMs: at, total: total, currency: currency, shop: text(o["shop"], maxShop), note: text(o["note"], maxNote),
            via: Read.named(o["via"]) ?? .typed)
    }

    public var json: JSONObject {
        var o = JSONObject(["v": .int(1), "at": .int(atMs), "total": .double(total), "currency": .string(currency)])
        if let s = Self.text(shop.map(JSONValue.string), Self.maxShop) { o["shop"] = .string(s) }
        if let n = Self.text(note.map(JSONValue.string), Self.maxNote) { o["note"] = .string(n) }
        o["via"] = .string(via.rawValue)
        return o
    }
}

/// How much a meal plan may buy.
public enum BuyingLevel: String, Sendable { case kitchen, few, free }

/// A weekly food budget, kept with its currency.
public struct FoodBudget: Equatable, Sendable {
    public var amount: Double
    public var currency: String

    /// `FoodBudget.read`: bounds checked before the amount is kept to two places.
    public static func read(_ v: JSONValue?) -> FoodBudget? {
        guard let o = v?.object, let a = o["amount"]?.number, a.isFinite, a >= 1, a <= 10_000,
            isCurrencyCode(o["currency"]), let currency = o["currency"]?.string
        else { return nil }
        return FoodBudget(amount: (a * 100).rounded() / 100, currency: currency)
    }

    public var json: JSONObject { JSONObject(["amount": .double(amount), "currency": .string(currency)]) }
}

extension TrainingProfile {
    /// The buying level kept in `rest`, as Dart reads it: an unknown one is absent.
    public var buying: BuyingLevel? { Read.named(rest["buying"]) }
    /// The food budget kept in `rest`, as Dart reads it: one out of bounds is absent.
    public var foodBudget: FoodBudget? { FoodBudget.read(rest["foodBudget"]) }
}

/// A shop as the spend figures take it: its document id and what it holds.
public struct LoggedFoodSpend: Equatable, Sendable {
    public var id: String
    public var entry: FoodSpend

    public init(id: String, entry: FoodSpend) {
        self.id = id
        self.entry = entry
    }
}

public struct SpendWeek: Equatable, Sendable {
    public var weekStart: DayKey
    public var total: Double
    public var shops: Int
}

/// The spend figures over local days in `zone`. Weeks run Monday to Sunday; a shop is in its local Monday's week.
public struct SpendFigures: Sendable {
    public var zone: TimeZone

    public init(zone: TimeZone) { self.zone = zone }

    func localDay(_ ms: Int64) -> DayKey {
        let c = DartDateTime.fields(ms * 1000, isUtc: false, zone: zone)
        return DayKey(year: c.year!, month: c.month!, day: c.day!)!
    }

    static func weekOf(_ day: DayKey) -> DayKey {
        let mondayBased = ((day.dayNumber + 3) % 7 + 7) % 7  // 1970-01-01 was a Thursday
        return day.adding(days: -mondayBased)
    }

    func firstWeek(_ today: DayKey, _ weeks: Int) -> DayKey { Self.weekOf(today).adding(days: -7 * (weeks - 1)) }

    /// `spendNewestFirst`: by the shop's own time, newest first, then id descending.
    public static func newestFirst(_ all: [LoggedFoodSpend]) -> [LoggedFoodSpend] {
        all.sorted { a, b in a.entry.atMs != b.entry.atMs ? a.entry.atMs > b.entry.atMs : dartLess(b.id, a.id) }
    }

    /// `spendCurrency`: the first shop's as given (callers pass newest first), else `fallback`.
    public static func currency(_ shops: [LoggedFoodSpend], fallback: String) -> String {
        shops.first?.entry.currency ?? fallback
    }

    /// `spendWeeks`: `weeks` weeks oldest first, the last holding `today`; totals summed in pence.
    public func weeks(_ all: [LoggedFoodSpend], today: DayKey, currency: String, weeks: Int = 5) -> [SpendWeek] {
        let first = firstWeek(today, weeks)
        let firstMs = midnightMs(first.text, zone)
        var pence = [Int64](repeating: 0, count: weeks)
        var shops = [Int](repeating: 0, count: weeks)
        for s in all where s.entry.currency == currency {
            let i = first.days(to: Self.weekOf(localDay(s.entry.atMs))) / 7
            if i < 0 || i >= weeks || s.entry.atMs < firstMs { continue }
            pence[i] += Int64((s.entry.total * 100).rounded())
            shops[i] += 1
        }
        return (0..<weeks).map {
            SpendWeek(weekStart: first.adding(days: 7 * $0), total: Double(pence[$0]) / 100, shops: shops[$0])
        }
    }

    /// `otherCurrencyShops`: shops from the first week on in another currency, left out of the totals.
    public func otherCurrencyShops(_ all: [LoggedFoodSpend], today: DayKey, currency: String, weeks: Int = 5) -> Int {
        let firstMs = midnightMs(firstWeek(today, weeks).text, zone)
        return all.filter { $0.entry.currency != currency && $0.entry.atMs >= firstMs }.count
    }

    /// `coachSpendJson`: the four weeks before this one and this week so far, numbers only; nil with no shop.
    public func coachJson(_ newestFirst: [LoggedFoodSpend], today: DayKey, fallbackCurrency: String, budget: Double? = nil)
        -> JSONObject?
    {
        let currency = Self.currency(newestFirst, fallback: fallbackCurrency)
        let weeks = weeks(newestFirst, today: today, currency: currency)
        if weeks.allSatisfy({ $0.shops == 0 }) { return nil }
        var o = JSONObject([
            "currency": .string(currency),
            "weeks": .array(
                weeks.dropLast().map {
                    .object(JSONObject(["weekStart": .string($0.weekStart.text), "total": .double($0.total)]))
                }),
            "thisWeek": .double(weeks.last!.total),
        ])
        if let budget { o["budget"] = .double(budget) }
        return o
    }
}
