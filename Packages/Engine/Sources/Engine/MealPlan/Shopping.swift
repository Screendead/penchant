import Foundation
import Store

/// How a recipe's ingredient is bought: tsp and tbsp are both a spoonful, which is never to buy.
public enum ShopMeasure: String, Sendable {
    case g, ml, item, spoon

    public static func of(_ unit: IngredientUnit) -> ShopMeasure {
        switch unit {
        case .g: .g
        case .ml: .ml
        case .item: .item
        case .tsp, .tbsp: .spoon
        }
    }

    public static func of(_ unit: KitchenUnit) -> ShopMeasure {
        switch unit {
        case .g: .g
        case .ml: .ml
        case .item: .item
        }
    }

    /// The kitchen's unit for it; a spoonful has none.
    public var kitchen: KitchenUnit? {
        switch self {
        case .g: .g
        case .ml: .ml
        case .item: .item
        case .spoon: nil
        }
    }
}

public struct ShoppingLine: Equatable, Sendable, Identifiable {
    /// `shopLineKey` on master, `sameName|measure`: the key a tick is stored under. A hand-added line's id is its
    /// `ShoppingExtra.id`.
    public var id: String
    public var name: String
    public var measure: ShopMeasure?
    public var need: Double?
    public var have: Double
    /// What the kitchen holds in another unit, in words; such a line is to check, not to buy.
    public var held: String?
    public var price: Double?
    public var ticked: Bool
    /// Added by hand, not from the plan.
    public var byHand: Bool
    /// The kitchen item this line was matched to, once the person confirmed or corrected the match.
    public var kitchenItemID: String?

    public init(
        id: String, name: String, measure: ShopMeasure?, need: Double?, have: Double = 0, held: String? = nil, price: Double? = nil,
        ticked: Bool = false, byHand: Bool = false, kitchenItemID: String? = nil
    ) {
        self.id = id
        self.name = name
        self.measure = measure
        self.need = need
        self.have = have
        self.held = held
        self.price = price
        self.ticked = ticked
        self.byHand = byHand
        self.kitchenItemID = kitchenItemID
    }

    public var toBuy: Double { max((need ?? 0) - have, 0) }

    /// What a tick adds to the kitchen: what is left to buy, a count whole; for a line the kitchen holds
    /// unmeasured, what the meals need; nothing measured for a spoon or a line added by hand.
    public var tickAmount: Double? {
        guard !byHand, let measure else { return nil }
        switch measure {
        case .spoon: return nil
        case .item: return (held == nil ? toBuy : need ?? 0).rounded(.up)
        default: return held == nil ? toBuy : need
        }
    }

    /// `toBuy` in its unit, a count whole since half an onion is bought as one; nil for a line with no amount.
    public func buyWords(_ locale: Locale) -> String? {
        guard let measure, need != nil else { return nil }
        return amountWords(measure == .item ? toBuy.rounded(.up) : toBuy, measure, locale: locale)
    }

    public func needWords(_ locale: Locale) -> String? {
        guard let measure, let need else { return nil }
        return amountWords(need, measure, locale: locale)
    }

    public func haveWords(_ locale: Locale) -> String? { measure.map { amountWords(have, $0, locale: locale) } }

    /// "Chicken thighs, 400 g"; a line with no amount is its name alone.
    public func shareWords(_ locale: Locale) -> String { buyWords(locale).map { "\(name), \($0)" } ?? name }
}

/// `shopLineKey`: the name as `sameName` reads it and how it is counted.
public func shopLineKey(_ name: String, _ measure: ShopMeasure) -> String { "\(sameName(name))|\(measure.rawValue)" }

/// The shopping list: what the plan's cooked meals from today to Sunday need, less what the kitchen holds, then the
/// lines added by hand. Derived, never stored; only ticks and hand-added lines are.
public struct ShoppingList: Equatable, Sendable {
    public var buy: [ShoppingLine] = []
    /// Spoonfuls with nothing held, and names held only in another unit.
    public var check: [ShoppingLine] = []
    /// How many things the kitchen already holds enough of.
    public var covered = 0
    /// The days counted: the later of today and the plan's Monday, to its Sunday. Nil with no plan.
    public var from: DayKey?
    public var to: DayKey?
    public var currency: String?

    public init() {}

    public var isEmpty: Bool { buy.isEmpty && check.isEmpty }

    /// `shoppingList` on master over the kitchen as it was before this week's ticks (the household's pending changes
    /// applied first), so a ticked line stays on the list; then `extras` appended to `buy` and the ticks marked. A
    /// need is covered when the same-unit amounts held reach it exactly (no epsilon). A meal a child on the milk
    /// ladder may not have is not on the plan by the time this runs, so its lines are already gone.
    public static func of(
        plan: MealPlan?, ticks: ShoppingTicks?, kitchen: [KitchenEntry], extras: ShoppingExtras?, today: DayKey,
        locale: Locale = Locale(identifier: "en_GB")
    ) -> ShoppingList {
        var list = ShoppingList()
        if let plan, let monday = DayKey(parsing: plan.weekStart) {
            let held = ticks.map { ShopKitchen.beforeTicks(ShopKitchen.withPending(kitchen, $0.pending, atMs: 0), $0) }
                ?? kitchen.map(\.item)
            list = derived(plan, kitchen: held, today: today, monday: monday, locale: locale)
            let ticked = Set(ticks?.lines.map(\.key) ?? [])
            for i in list.buy.indices { list.buy[i].ticked = ticked.contains(list.buy[i].id) }
            for i in list.check.indices { list.check[i].ticked = ticked.contains(list.check[i].id) }
        }
        for extra in extras?.lines ?? [] {
            list.buy.append(
                ShoppingLine(
                    id: extra.id, name: extra.name, measure: extra.unit.map(ShopMeasure.of), need: extra.amount,
                    ticked: extra.tickedAtMs != nil, byHand: true))
        }
        return list
    }

    static func derived(_ plan: MealPlan, kitchen: [KitchenItem], today: DayKey, monday: DayKey, locale: Locale) -> ShoppingList {
        let sunday = monday.adding(days: 6)
        let from = today > monday ? today : monday
        var order: [String] = []
        var needs: [String: (name: String, measure: ShopMeasure, need: Double)] = [:]
        for day in plan.days where day.day >= from.text && day.day <= sunday.text {
            for meal in day.meals where meal.leftover == nil {
                for i in meal.ingredients {
                    let measure = ShopMeasure.of(i.unit)
                    let amount = i.unit == .tbsp ? i.amount * 3 : i.amount
                    let key = shopLineKey(i.name, measure)
                    if needs[key] != nil {
                        needs[key]!.need += amount
                    } else {
                        order.append(key)
                        needs[key] = (i.name, measure, amount)
                    }
                }
            }
        }
        var held: [String: [KitchenItem]] = [:]
        for k in kitchen { held[sameName(k.name), default: []].append(k) }

        var list = ShoppingList()
        list.from = from
        list.to = sunday
        list.currency = plan.currency
        for key in order {
            let n = needs[key]!
            let items = held[sameName(n.name)] ?? []
            let unit = n.measure.kitchen
            let have = unit.map { u in items.filter { $0.unit == u }.reduce(0) { $0 + ($1.amount ?? 0) } } ?? 0
            let price = n.measure == .spoon ? nil : plan.prices.first { sameName($0.name) == sameName(n.name) }?.price
            let line = ShoppingLine(id: key, name: n.name, measure: n.measure, need: n.need, have: have, price: price)
            if have >= n.need {
                list.covered += 1
            } else if n.measure == .spoon {
                // A spoonful is a staple: in when the kitchen holds it at all, else worth a look.
                if items.isEmpty { list.check.append(line) } else { list.covered += 1 }
            } else if !items.isEmpty && have == 0 && items.allSatisfy({ $0.unit != unit }) {
                list.check.append(
                    ShoppingLine(
                        id: key, name: n.name, measure: n.measure, need: n.need,
                        held: items.map { kitchenAmountWords($0, locale: locale) }.joined(separator: ", ")))
            } else {
                list.buy.append(line)
            }
        }
        let byName: (ShoppingLine, ShoppingLine) -> Bool = {
            sameName($0.name).utf16.lexicographicallyPrecedes(sameName($1.name).utf16)
        }
        list.buy.sort(by: byName)
        list.check.sort(by: byName)
        return list
    }

    /// The coach's estimates of what is to buy, added up; nil with none.
    public var estimatedCost: Double? {
        let prices = buy.compactMap(\.price)
        return prices.isEmpty ? nil : prices.reduce(0, +)
    }

    /// The list as plain text for the share sheet, less the lines already ticked: "Shopping for meals from 16 Dec",
    /// the lines to buy, then those to check. `weekStart` is the first day counted (`from`).
    public func shareText(from weekStart: DayKey, locale: Locale) -> String {
        let left = buy.filter { !$0.ticked }
        let toCheck = check.filter { !$0.ticked }
        var lines = ["Shopping for meals from \(shortDate(weekStart, locale))", ""]
        lines += left.map { $0.shareWords(locale) }
        if !toCheck.isEmpty { lines += ["", "Check there is enough:"] + toCheck.map(\.name) }
        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// "16 Dec", as Dart's `DateFormat.MMMd` writes it for the person's region.
func shortDate(_ day: DayKey, _ locale: Locale) -> String {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    let date = c.date(from: DateComponents(year: day.year, month: day.month, day: day.day))!
    let style = Date.FormatStyle(date: .omitted, time: .omitted, locale: locale, calendar: c, timeZone: c.timeZone)
        .day().month(.abbreviated)
    return date.formatted(style)
}

/// `amountWords`: whole grams and millilitres, kilograms and litres from 1000 to two places, a count to a half, a
/// spoon as tbsp when it is whole ones, else tsp to one place.
public func amountWords(_ v: Double, _ m: ShopMeasure, locale: Locale) -> String {
    func n(_ x: Double, _ places: Int) -> String { DartNumber.format(x, places: places, locale: locale) }
    switch m {
    case .g where v >= 1000: return "\(n(v / 1000, 2)) kg"
    case .g: return "\(n(v.rounded(.up), 0)) g"
    case .ml where v >= 1000: return "\(n(v / 1000, 2)) L"
    case .ml: return "\(n(v.rounded(.up), 0)) ml"
    case .item: return n((v * 2).rounded(.up) / 2, 1)
    case .spoon where v >= 3 && (v / 3) == (v / 3).rounded(): return "\(n(v / 3, 0)) tbsp"
    case .spoon: return "\(n(v, 1)) tsp"
    }
}

/// The plain words of what a kitchen item holds: "600 g", "3", "some".
public func kitchenAmountWords(_ item: KitchenItem, locale: Locale) -> String {
    guard let unit = item.unit, let amount = item.amount else { return "some" }
    return amountWords(amount, .of(unit), locale: locale)
}

/// Dart's `NumberFormat.decimalPattern` with `maximumFractionDigits`: the fraction rounded half away from zero on the
/// double itself (so 1.005 to two places is 1), trailing zeros dropped, the whole part grouped by threes.
enum DartNumber {
    static func format(_ x: Double, places: Int, locale: Locale) -> String {
        let scale = pow(10, Double(places))
        var whole = x.rounded(.towardZero)
        var fraction = ((x - whole) * scale).rounded()
        if fraction >= scale {
            whole += 1
            fraction -= scale
        }
        let group = locale.groupingSeparator ?? ","
        let decimal = locale.decimalSeparator ?? "."
        var digits = Array(String(Int64(whole)))
        var grouped = ""
        while digits.count > 3 {
            grouped = group + String(digits.suffix(3)) + grouped
            digits.removeLast(3)
        }
        grouped = String(digits) + grouped
        guard places > 0, fraction > 0 else { return grouped }
        var f = String(Int64(fraction))
        f = String(repeating: "0", count: places - f.count) + f
        while f.hasSuffix("0") { f.removeLast() }
        return grouped + decimal + f
    }
}

/// The kitchen arithmetic of ticks (`shopping_ticks.dart` on master), for the list. Actions repeat the write side on
/// the documents' JSON, which keeps keys this build does not know.
public enum ShopKitchen {
    /// `untickedItem`: `item` with the tick's amount taken off; nil when nothing is left (1e-9); `item` unchanged
    /// when it no longer holds the tick's unit.
    public static func unticked(_ item: KitchenItem, added: Double?, unit: KitchenUnit?) -> (left: KitchenItem?, changed: Bool) {
        if item.unit != unit { return (item, false) }
        guard let added, let amount = item.amount else { return (nil, true) }
        let rest = amount - added
        if rest <= 1e-9 { return (nil, true) }
        var out = item
        out.amount = rest
        return (out, true)
    }

    /// `kitchenBeforeTicks`: each tick's amount taken off the item it went into, an item left with nothing gone.
    public static func beforeTicks(_ kitchen: [KitchenEntry], _ ticks: ShoppingTicks) -> [KitchenItem] {
        var byItem: [String: [ShopTick]] = [:]
        for line in ticks.lines { byItem[line.tick.item, default: []].append(line.tick) }
        return kitchen.compactMap { k in
            var left: KitchenItem? = k.item
            for t in byItem[k.id] ?? [] { left = left.flatMap { unticked($0, added: t.added, unit: t.unit).left } }
            return left
        }
    }

    /// `PendingKitchen.applyTo`: `current` once the change lands on it at `atMs`; nil when the item is gone.
    public static func apply(_ p: PendingKitchen, to current: KitchenItem?, atMs: Int64) -> KitchenItem? {
        if p.take {
            guard let current else { return nil }
            let (left, changed) = unticked(current, added: p.added, unit: p.unit)
            guard changed else { return current }
            guard var left else { return nil }
            left.atMs = atMs
            left.via = .person
            return left
        }
        guard var current else {
            var o = JSONObject(["v": .int(1), "name": .string(p.name), "place": .string(p.place.rawValue)])
            if let added = p.added, let unit = p.unit {
                o["amount"] = .double(added)
                o["unit"] = .string(unit.rawValue)
            }
            o["at"] = .int(atMs)
            o["via"] = .string(KitchenVia.person.rawValue)
            return KitchenItem.read(o)
        }
        guard let added = p.added, current.unit == p.unit, let amount = current.amount else { return current }
        let total = amount + added
        if total > 100_000 { return current }
        current.amount = total
        current.atMs = atMs
        current.via = .person
        return current
    }

    /// `kitchenWithPending`: the kitchen with the household's waiting changes applied in order.
    public static func withPending(_ kitchen: [KitchenEntry], _ pending: [PendingKitchen], atMs: Int64) -> [KitchenEntry] {
        if pending.isEmpty { return kitchen }
        var order = kitchen.map(\.id)
        var byID: [String: KitchenEntry] = [:]
        for k in kitchen { byID[k.id] = k }
        for p in pending {
            let had = byID[p.item]
            let next = apply(p, to: had?.item, atMs: atMs)
            if next == had?.item { continue }
            if !order.contains(p.item) { order.append(p.item) }
            byID[p.item] = next.map { KitchenEntry(id: p.item, item: $0, createdAtMs: had?.createdAtMs ?? atMs) }
        }
        return order.compactMap { byID[$0] }
    }
}

/// A receipt's total, read on the phone from recognised lines (`receipt_reading.dart` on master). It never guesses:
/// a total is proposed only when every line that names one agrees.
public struct ReceiptReading: Equatable, Sendable {
    public var choices: [Double] = []
    /// Set only when the lines agree on one total.
    public var proposed: Double?

    public init(choices: [Double] = [], proposed: Double? = nil) {
        self.choices = choices
        self.proposed = proposed
    }

    // Dart's `\d` is ASCII, so `[0-9]`: ICU's `\d` takes every script's digits.
    nonisolated(unsafe) private static let totalWord = try! NSRegularExpression(
        pattern:
            #"\b(grand\s+total|total(\s+due|\s+to\s+pay)?|balance(\s+due|\s+to\s+pay)?|amount\s+(due|paid)|to\s+pay)\b"#,
        options: [.caseInsensitive])
    nonisolated(unsafe) private static let notTheTotal = try! NSRegularExpression(
        pattern: #"\b(sub\s*-?\s*total|savings?|discounts?|promo|vat|tax|points|change|cashback|tips?)\b"#,
        options: [.caseInsensitive])
    nonisolated(unsafe) private static let money = try! NSRegularExpression(
        pattern: #"(?<![0-9.,])[£$€]?\s?([0-9]{1,5})[.,]([0-9]{2})(?![0-9])"#)

    private static func matches(_ r: NSRegularExpression, _ s: String) -> Bool {
        r.firstMatch(in: s, range: NSRange(location: 0, length: (s as NSString).length)) != nil
    }

    private static func amounts(_ line: String) -> [Double] {
        let ns = line as NSString
        return money.matches(in: line, range: NSRange(location: 0, length: ns.length)).compactMap { m in
            let text = "\(ns.substring(with: m.range(at: 1))).\(ns.substring(with: m.range(at: 2)))"
            return FoodSpend.boundedTotal(Double(text).map(JSONValue.double))
        }
    }

    public static func read(_ lines: [String]) -> ReceiptReading {
        var found: [Double] = []
        for (i, line) in lines.enumerated() {
            guard matches(totalWord, line), !matches(notTheTotal, line) else { continue }
            let here = amounts(line)
            let next = here.isEmpty && i + 1 < lines.count ? amounts(lines[i + 1]) : []
            if let total = here.last ?? next.first, !found.contains(total) { found.append(total) }
        }
        return ReceiptReading(choices: found, proposed: found.count == 1 ? found[0] : nil)
    }
}
