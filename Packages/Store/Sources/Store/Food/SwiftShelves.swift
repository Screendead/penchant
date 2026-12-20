import Foundation

// The shelf documents only the Swift app reads: the frozen app never opens them, so their shapes are this file's.
// Each keeps the keys it does not know (`rest`) so a later build's additions survive an older build's rewrite.

/// A line a person added to the shopping list by hand ("bin bags").
public struct ShoppingExtra: Equatable, Sendable, Identifiable {
    public static let maxName = 100

    public var id: String
    public var name: String
    /// With `unit`, or neither.
    public var amount: Double?
    public var unit: KitchenUnit?
    public var atMs: Int64
    /// When it was ticked; nil while still to buy.
    public var tickedAtMs: Int64?

    public init(id: String, name: String, amount: Double? = nil, unit: KitchenUnit? = nil, atMs: Int64, tickedAtMs: Int64? = nil) {
        self.id = id
        self.name = name
        self.amount = amount
        self.unit = unit
        self.atMs = atMs
        self.tickedAtMs = tickedAtMs
    }

    static func read(_ v: JSONValue) -> ShoppingExtra? {
        guard let o = v.object, let id = o["id"]?.string, !id.isEmpty, DartText.length(id) <= 40,
            let name = o["name"]?.string.map(DartText.collapse), !name.isEmpty, DartText.length(name) <= maxName,
            case .int(let at)? = o["at"]
        else { return nil }
        let amount = kitchenAmount(o["amount"])
        let unit: KitchenUnit? = Read.named(o["unit"])
        let measured = amount != nil && unit != nil
        return ShoppingExtra(
            id: id, name: name, amount: measured ? amount : nil, unit: measured ? unit : nil, atMs: at, tickedAtMs: o["ticked"]?.int)
    }

    var json: JSONObject {
        var o = JSONObject(["id": .string(id), "name": .string(name)])
        if let amount { o["amount"] = .double(amount) }
        if let unit { o["unit"] = .string(unit.rawValue) }
        o["at"] = .int(atMs)
        if let tickedAtMs { o["ticked"] = .int(tickedAtMs) }
        return o
    }
}

/// `shoppingLists/{uid}` or the household's `settings/shopping`.
public struct ShoppingExtras: Equatable, Sendable {
    static let keys: Set<String> = ["v", "lines"]
    public static let maxLines = 200

    public var lines: [ShoppingExtra]
    public var rest: JSONObject

    public init(lines: [ShoppingExtra] = [], rest: JSONObject = JSONObject()) {
        self.lines = lines
        self.rest = rest
    }

    public static func read(_ v: JSONValue) -> ShoppingExtras? {
        guard let o = v.object else { return nil }
        return ShoppingExtras(
            lines: Array((o["lines"]?.array ?? []).compactMap(ShoppingExtra.read).prefix(maxLines)), rest: unknownKeys(o, keys))
    }

    public var json: JSONObject {
        var o = JSONObject(["v": .int(1), "lines": .array(lines.map { .object($0.json) })])
        for (k, v) in rest where o[k] == nil { o[k] = v }
        return o
    }
}

/// The household's `settings/dinner`: the one dinner time, minutes after midnight.
public struct DinnerSettings: Equatable, Sendable {
    static let keys: Set<String> = ["v", "minute"]
    public static let defaultMinute = 19 * 60

    public var minute: Int
    public var rest: JSONObject

    public init(minute: Int, rest: JSONObject = JSONObject()) {
        self.minute = minute
        self.rest = rest
    }

    public static func read(_ v: JSONValue) -> DinnerSettings? {
        guard let o = v.object, let m = o["minute"]?.int, (0..<1440).contains(m) else { return nil }
        return DinnerSettings(minute: Int(m), rest: unknownKeys(o, keys))
    }

    public var json: JSONObject {
        var o = JSONObject(["v": .int(1), "minute": .int(Int64(minute))])
        for (k, v) in rest where o[k] == nil { o[k] = v }
        return o
    }
}

/// A stretch of time, in epoch milliseconds. Never a title, a place or a calendar's name.
public struct BusySpan: Hashable, Sendable {
    public var startMs: Int64
    public var endMs: Int64

    public init(startMs: Int64, endMs: Int64) {
        self.startMs = startMs
        self.endMs = endMs
    }

    public func overlaps(_ other: BusySpan) -> Bool { startMs < other.endMs && other.startMs < endMs }
}

/// `households/{hid}/eveningSpans/{uid}`: one member's busy evenings, 14:00 to midnight over the next 14 days,
/// rewritten whole by that member's phone and deleted when their calendar switch goes off.
public struct EveningSpans: Equatable, Sendable {
    public static let days = 14
    public static let fromMinute = 14 * 60
    public static let maxSpans = 200

    /// When the member's phone last read its calendar.
    public var atMs: Int64
    public var spans: [BusySpan]

    public init(atMs: Int64, spans: [BusySpan]) {
        self.atMs = atMs
        self.spans = spans
    }

    public static func read(_ v: JSONValue) -> EveningSpans? {
        guard let o = v.object, case .int(let at)? = o["at"] else { return nil }
        let spans = (o["spans"]?.array ?? []).prefix(maxSpans).compactMap { s -> BusySpan? in
            guard let p = s.array, p.count == 2, let a = p[0].int, let b = p[1].int, a < b else { return nil }
            return BusySpan(startMs: a, endMs: b)
        }
        return EveningSpans(atMs: at, spans: Array(spans))
    }

    public var json: JSONObject {
        JSONObject([
            "v": .int(1), "at": .int(atMs),
            "spans": .array(spans.prefix(Self.maxSpans).map { .array([.int($0.startMs), .int($0.endMs)]) }),
        ])
    }
}

/// How a dish's per-100 g figures were reached.
public enum FiguresBasis: String, Sendable { case calculated, est }

/// A calendar block of one dinner: the cook's prep or one eater's meal.
public struct MealBlock: Equatable, Sendable {
    public enum Kind: String, Sendable { case prep, eat }
    public var kind: Kind
    /// A member's uid or a child's document id. Never written into a calendar event.
    public var who: String
    public var startMs: Int64
    public var endMs: Int64

    public init(kind: Kind, who: String, startMs: Int64, endMs: Int64) {
        self.kind = kind
        self.who = who
        self.startMs = startMs
        self.endMs = endMs
    }

    static func read(_ v: JSONValue) -> MealBlock? {
        guard let o = v.object, let kind: Kind = Read.named(o["kind"]), let who = o["for"]?.string, !who.isEmpty,
            let a = o["start"]?.int, let b = o["end"]?.int, a < b
        else { return nil }
        return MealBlock(kind: kind, who: who, startMs: a, endMs: b)
    }

    var json: JSONObject {
        JSONObject(["kind": .string(kind.rawValue), "for": .string(who), "start": .int(startMs), "end": .int(endMs)])
    }
}

/// What the Swift app knows about one planned meal beyond the frozen app's meal shape.
public struct MealExtra: Equatable, Sendable {
    static let keys: Set<String> = [
        "per100", "basis", "est", "grams", "tags", "portions", "prepStart", "prepMinutes", "eaters", "saved", "blocks", "milkForm",
    ]

    /// Per 100 g of the cooked dish. With `grams`, the source of the meal's stored per-serving figures, which are
    /// derived from these on save and never edited apart.
    public var per100: JSONObject?
    public var basis: FiguresBasis?
    /// The ingredients whose figures were estimated, when `basis` is `est`.
    public var estimated: [String]
    /// The whole dish's weight.
    public var grams: Double?
    /// Chip words, each from a check that passed the meal ("Milk-free", "30 min").
    public var tags: [String]
    /// Each eater's grams, by member uid or child id, worked out by the phone that planned.
    public var portions: [(who: String, grams: Double)]
    /// `HH:mm`.
    public var prepStart: String?
    public var prepMinutes: Int?
    public var eaters: [String]
    /// Members out at dinner time who asked for a portion kept.
    public var saved: [String]
    public var blocks: [MealBlock]
    /// The dish's milk form (`MilkForm` in the engine), set only from the fixed sources or the parent's pick.
    public var milkForm: String?
    public var rest: JSONObject

    public init() {
        estimated = []
        tags = []
        portions = []
        eaters = []
        saved = []
        blocks = []
        rest = JSONObject()
    }

    static func read(_ v: JSONValue) -> MealExtra? {
        guard let o = v.object else { return nil }
        func strings(_ key: String, _ max: Int) -> [String] {
            Array((o[key]?.array ?? []).compactMap(\.string).filter { !$0.isEmpty && DartText.length($0) <= 128 }.prefix(max))
        }
        var e = MealExtra()
        e.per100 = o["per100"]?.object
        e.basis = Read.named(o["basis"])
        e.estimated = strings("est", 15)
        e.grams = o["grams"]?.number.flatMap { $0.isFinite && $0 > 0 && $0 <= 50_000 ? $0 : nil }
        e.tags = strings("tags", 12)
        e.portions = (o["portions"]?.object).map { p in
            p.compactMap { k, v in v.number.flatMap { $0.isFinite && $0 > 0 && $0 <= 5000 ? (who: k, grams: $0) : nil } }
        } ?? []
        e.prepStart = o["prepStart"]?.string
        e.prepMinutes = o["prepMinutes"]?.int.flatMap { (1...Int64(PlanBounds.maxMinutes)).contains($0) ? Int($0) : nil }
        e.eaters = strings("eaters", 8)
        e.saved = strings("saved", 2)
        e.blocks = Array((o["blocks"]?.array ?? []).compactMap(MealBlock.read).prefix(16))
        e.milkForm = o["milkForm"]?.string
        e.rest = unknownKeys(o, keys)
        return e
    }

    var json: JSONObject {
        var o = JSONObject()
        if let per100 { o["per100"] = .object(per100) }
        if let basis { o["basis"] = .string(basis.rawValue) }
        if !estimated.isEmpty { o["est"] = .array(estimated.map(JSONValue.string)) }
        if let grams { o["grams"] = .double(grams) }
        if !tags.isEmpty { o["tags"] = .array(tags.map(JSONValue.string)) }
        if !portions.isEmpty { o["portions"] = .object(JSONObject(entries: portions.map { ($0.who, .double($0.grams)) })) }
        if let prepStart { o["prepStart"] = .string(prepStart) }
        if let prepMinutes { o["prepMinutes"] = .int(Int64(prepMinutes)) }
        if !eaters.isEmpty { o["eaters"] = .array(eaters.map(JSONValue.string)) }
        if !saved.isEmpty { o["saved"] = .array(saved.map(JSONValue.string)) }
        if !blocks.isEmpty { o["blocks"] = .array(blocks.map { .object($0.json) }) }
        if let milkForm { o["milkForm"] = .string(milkForm) }
        for (k, v) in rest where o[k] == nil { o[k] = v }
        return o
    }

    public static func == (a: MealExtra, b: MealExtra) -> Bool { a.json == b.json }
}

/// `mealExtras/{planID}`, own or household: every meal of one plan by `PlannedMealRef.id`.
public struct MealExtras: Equatable, Sendable {
    static let keys: Set<String> = ["v", "meals"]

    public var meals: [(id: String, extra: MealExtra)]
    public var rest: JSONObject

    public init(meals: [(id: String, extra: MealExtra)] = [], rest: JSONObject = JSONObject()) {
        self.meals = meals
        self.rest = rest
    }

    public subscript(_ mealID: String) -> MealExtra? { meals.first { $0.id == mealID }?.extra }

    public static func read(_ v: JSONValue) -> MealExtras? {
        guard let o = v.object else { return nil }
        let meals = (o["meals"]?.object).map { m in m.compactMap { k, v in MealExtra.read(v).map { (id: k, extra: $0) } } } ?? []
        return MealExtras(meals: meals, rest: unknownKeys(o, keys))
    }

    public var json: JSONObject {
        var o = JSONObject(["v": .int(1), "meals": .object(JSONObject(entries: meals.map { ($0.id, .object($0.extra.json)) }))])
        for (k, v) in rest where o[k] == nil { o[k] = v }
        return o
    }

    public static func == (a: MealExtras, b: MealExtras) -> Bool { a.json == b.json }
}
