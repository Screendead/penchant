import Foundation
import Store

extension ActionArea {
    /// `meal.log`, `meal.fix`, `meal.delete`, `meal.countAs`: `meals` documents through `Writes.createRecord(.meals, …)`.
    static var meals: ActionArea {
        ActionArea(
            actions: [MealLog.self, MealFix.self, MealDelete.self, MealCountAs.self],
            what: [
                (MealLog.id, "A meal"), (MealFix.id, "A change to a meal"), (MealDelete.id, "Deleting a meal"),
                (MealCountAs.id, "What a meal counts as"),
            ])
    }
}

/// One thing eaten, as an action takes it: the figures are for the whole amount, and a nutrient left out is not
/// known, never 0.
public struct MealItemInput: Codable, Sendable, Equatable {
    public var name: String
    public var amount: Double
    /// `g`, `ml`, `serving` or `pack`.
    public var unit: String
    /// Nil or true: an estimate, not a label's figures.
    public var est: Bool?
    /// By `Nutrient` raw value.
    public var nutrients: [String: Double]?
    /// It came from the saved food called `name`.
    public var food: Bool?
    /// The habits it counts to: an entry each, made with the meal.
    public var counts: [MealCountInput]?

    public init(
        name: String, amount: Double, unit: String, est: Bool? = nil, nutrients: [String: Double]? = nil,
        food: Bool? = nil, counts: [MealCountInput]? = nil
    ) {
        self.name = name
        self.amount = amount
        self.unit = unit
        self.est = est
        self.nutrients = nutrients
        self.food = food
        self.counts = counts
    }

    /// Had again, it counts as it did.
    public init(_ item: MealItem) {
        self.init(
            name: item.name, amount: item.amount, unit: item.unit.rawValue, est: item.est,
            nutrients: Dictionary(uniqueKeysWithValues: item.nutrients.values.map { ($0.key.rawValue, $0.value) }),
            food: item.saved ? true : nil,
            counts: item.counts.map { $0.map { MealCountInput(habitId: $0.habit, quantity: $0.amount) } })
    }

    /// As stored, without what it counts as: that names entries, which `OneEvent` makes.
    var json: JSONObject {
        var n = JSONObject()
        for k in Nutrient.allCases { if let v = nutrients?[k.rawValue] { n[k.rawValue] = MealRules.number(v) } }
        var o = JSONObject(["name": .string(name)])
        if food == true { o["food"] = .bool(true) }
        o["amount"] = MealRules.number(amount)
        o["unit"] = .string(unit)
        o["est"] = .bool(est != false)
        o["nutrients"] = .object(n)
        return o
    }
}

enum MealRules {
    static let maxItems = 12
    /// `Sealer.sealFile`'s 16 KiB bucket less its length prefix (meal.dart `maxMealBytes`).
    static let maxBytes = 16384 - 4
    static let time = Schema.string(pattern: "^([01][0-9]|2[0-3]):[0-5][0-9]$")
    static let text = Schema.string(minUTF16: 1, maxUTF16: 300)

    static func most(_ n: Nutrient) -> Double {
        switch unit(n) {
        case "kcal": 8000
        case "g": 5000
        case "mg": 100_000
        default: 1_000_000
        }
    }

    static func unit(_ n: Nutrient) -> String {
        if n == .kcal { return "kcal" }
        if n.rawValue.hasSuffix("Mg") { return "mg" }
        if n.rawValue.hasSuffix("Ug") { return "ug" }
        return "g"
    }

    static let nutrients = Schema.object(
        properties: Nutrient.allCases.map { ($0.rawValue, Schema.number(maximum: most($0), refusal: .amount)) },
        required: [])

    static let item = Schema.object(
        properties: [
            ("name", .string(minUTF16: 1, maxUTF16: 60)),
            ("amount", .number(exclusiveMinimum: 0, maximum: 5000, refusal: .amount)),
            ("unit", .string(values: ["g", "ml", "serving", "pack"], refusal: .unit)),
            ("est", .boolean), ("nutrients", nutrients), ("food", .boolean),
            ("counts", .array(items: MealCountInput.schema, maxItems: 4)),
        ], required: ["name", "amount", "unit"])

    static let items = Schema.array(items: item, maxItems: maxItems)

    /// `numberOut`: a whole double written as an integer.
    static func number(_ v: Double) -> JSONValue {
        v == v.rounded() && abs(v) < 9.2e18 ? .int(Int64(v)) : .double(v)
    }

    /// nutrients.dart `checkNutrients`, which the server runs too: `amount` for a misread figure, `changed` for
    /// energy far from what the macros give. `weight`: the item's grams or millilitres, when given in them.
    static func check(_ n: [String: Double], weight: Double?) -> RefusalCode? {
        var v = [Nutrient: Double]()
        for k in Nutrient.allCases { if let x = n[k.rawValue] { v[k] = x } }
        func of(_ k: Nutrient) -> Double { v[k] ?? 0 }
        if v.contains(where: { $0.value < 0 || !$0.value.isFinite || $0.value > most($0.key) }) { return .amount }
        if let weight {
            if of(.kcal) > 9 * weight { return .amount }
            if v.contains(where: { unit($0.key) == "g" && $0.value > weight }) { return .amount }
            let all = of(.proteinG) + of(.carbG) + of(.fatG) + of(.fibreG) + of(.saltG) + of(.alcoholG)
            if all > 1.05 * weight { return .amount }
        }
        for (part, whole) in [(Nutrient.sugarG, Nutrient.carbG), (.satFatG, .fatG)] {
            if let p = v[part], let w = v[whole], p > w + 0.5 { return .amount }
        }
        if let kcal = v[.kcal], let p = v[.proteinG], let c = v[.carbG], let f = v[.fatG] {
            let sum = 4 * p + 4 * c + 9 * f + 2 * of(.fibreG) + 7 * of(.alcoholG)
            let apart = abs(kcal - sum)
            if apart > 30 && apart > 0.25 * sum { return .changed }
        }
        return nil
    }

    static func itemCodes(_ items: [MealItemInput]) -> [RefusalCode] {
        for i in items {
            guard let unit = AmountUnit(rawValue: i.unit) else { return [.unit] }
            let weight: Double? = unit == .g || unit == .ml ? i.amount : nil
            if let code = check(i.nutrients ?? [:], weight: weight) { return [code] }
        }
        return []
    }

    /// `future` when the day, or the time on today, has not come yet.
    static func whenCodes(day: String, time: String?, ctx: ActionContext) -> [RefusalCode] {
        guard let d = DayKey(parsing: day) else { return [.shape] }
        if d > ctx.today { return [.future] }
        if d == ctx.today, let time, time > clock(ctx.now, ctx: ctx) { return [.future] }
        return []
    }

    static func clock(_ date: Date, ctx: ActionContext) -> String {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = ctx.timeZone
        let p = c.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", p.hour ?? 0, p.minute ?? 0)
    }

    /// The stored meal with the entries its items name, by the item's place.
    static func linked(_ content: JSONObject, _ links: [Int: [ItemCount]]) -> JSONObject {
        guard !links.isEmpty else { return content }
        var content = content
        content["items"] = .array(
            (content["items"]?.array ?? []).enumerated().map { n, v in
                guard let counts = links[n], var item = v.object else { return v }
                item["counts"] = .array(counts.map { .object($0.json) })
                return .object(item)
            })
        return content
    }

    /// Nil when the frozen reader would drop it or an item, or it would not fit its envelope: what this build
    /// writes, every build reads.
    static func readable(_ o: JSONObject) -> Bool {
        guard let meal = Meal.read(.object(o)), meal.items.count == (o["items"]?.array?.count ?? 0) else { return false }
        return JSON.encode(.object(o)).count <= maxBytes
    }

    static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .amount: "Those figures can't all be right for that amount. Check them against the label."
        case .changed: "The energy doesn't match the protein, carbs and fat. Check the figures."
        case .unit: "Give the amount in grams, millilitres, servings or packs."
        case .long: "That meal is too long to save. Split it in two."
        case .already: "That meal already counts as a habit entry. Change the entry instead."
        case .unknownHabit, .archived, .tooManyTags: EntryRules.sharedWords[code]
        default: RecordRules.words(code, thing: "meal")
        }
    }

    /// The stored meal as it opened, keys this build does not know included.
    static func existing(_ id: String, in journal: Journal) async throws -> (SealedRecord, JSONObject, Meal)? {
        guard let r = try await journal.record(.meals, id: id), let o = r.opened, let meal = Meal.read(.object(o)) else {
            return nil
        }
        return (r, o, meal)
    }

    static func existingCodes(_ id: String, in journal: Journal) async throws -> [RefusalCode] {
        let (r, codes) = try await RecordRules.existing(.meals, id, in: journal)
        if !codes.isEmpty { return codes }
        return r?.opened.flatMap { Meal.read(.object($0)) } == nil ? [.gone] : []
    }
}

/// `meal.log` (alias `log_meal`): one meal with its words and items, and an entry for each habit an item counts to.
/// Words with no items is a meal whose figures are not known.
public enum MealLog: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var day: String
        /// `HH:mm`, local.
        public var time: String?
        public var text: String
        public var items: [MealItemInput]
        /// An entry already logged that this food is: one event, so nothing more is counted.
        public var entryId: String?
        public init(day: String, time: String? = nil, text: String, items: [MealItemInput] = [], entryId: String? = nil) {
            self.entryId = entryId
            self.day = day
            self.time = time
            self.text = text
            self.items = items
        }
    }

    public static let id = ActionID("meal.log")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("log.meal"), .coach]
    public static let schema = Schema.object(
        properties: [
            ("day", RecordRules.day), ("time", MealRules.time), ("text", MealRules.text), ("items", MealRules.items),
            ("entryId", RecordRules.id),
        ], required: ["day", "text", "items"])
    public static let codes: [RefusalCode] = [
        .shape, .future, .unit, .amount, .changed, .long, .unknownHabit, .archived, .locked, .tooManyTags,
    ]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        let when = MealRules.whenCodes(day: i.day, time: i.time, ctx: ctx)
        if !when.isEmpty { return when }
        let items = MealRules.itemCodes(i.items)
        if !items.isEmpty { return items }
        let habits = try await OneEvent.codes(i.items, in: journal, ctx: ctx)
        if !habits.isEmpty { return habits }
        return MealRules.readable(content(i, ctx: ctx)) ? [] : [.long]
    }

    static func content(_ i: Input, ctx: ActionContext) -> JSONObject {
        var o = JSONObject(["v": .int(1), "day": .string(i.day)])
        if let t = i.time { o["time"] = .string(t) }
        o["text"] = .string(i.text.trimmingCharacters(in: .whitespacesAndNewlines))
        o["items"] = .array(i.items.map { .object($0.json) })
        o["at"] = .int(RecordRules.ms(ctx.now))
        // The frozen app hides a `tap` meal with no items as settled, so a screen's meal is `food`; a meal told to
        // the coach carries no `via`.
        if ctx.via != .coach && ctx.via != .spoken { o["via"] = .string(MealVia.food.rawValue) }
        return o
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        var content = content(i, ctx: ctx)
        guard let meal = Meal.read(.object(content)) else { throw WriteRefusal.badShape }
        var made = OneEvent.Made()
        if let entryId = i.entryId {
            guard let entry = try await journal.entry(id: entryId), !i.items.isEmpty else { throw UndoGone() }
            made.links = [0: [ItemCount(habit: entry.viceID, amount: OneEvent.value(entry), entry: entry.id)]]
        } else {
            made = try await OneEvent.entries(
                Array(i.items.enumerated()), at: MealCountAs.at(meal, ctx: ctx), in: journal, ctx: ctx, sealer: sealer)
        }
        content = MealRules.linked(content, made.links)
        guard MealRules.readable(content) else { throw WriteRefusal.badShape }
        let id = made.first ?? ctx.newID()
        let write = try Writes.createRecord(
            .meals, id: id, ownerID: ctx.person, createdAt: ctx.now, content: content, sealer: sealer)
        let ref = RecordRef(.meals, id)
        return Change(
            writes: made.change.writes + [write], refs: [ref] + made.change.refs,
            undo: (made.change.undo ?? []) + [.deleteRecord(ref)])
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        let habits = try await journal.habits()
        let counts = i.items.flatMap { $0.counts ?? [] }.compactMap { c in
            habits.first { $0.id == c.habitId }.map { " \(Wording.logged(c.quantity, of: $0, ctx: ctx))." }
        }
        // A drink's "0 g protein" says nothing.
        let protein = i.items.compactMap { $0.nutrients?[Nutrient.proteinG.rawValue] }.reduce(0, +)
        let tail = protein < 0.5 ? "" : " \(Wording.number(protein.rounded(), ctx: ctx)) g protein."
        return "Logged: \(i.text.trimmingCharacters(in: .whitespacesAndNewlines))." + counts.joined() + tail
    }

    public static func words(_ code: RefusalCode) -> String? { MealRules.words(code) }
}

/// `meal.fix` (alias `fix_meal`): a meal's day, time, words or items. Anything left out stays as stored, and the entries its
/// items count as follow it.
public enum MealFix: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var mealId: String
        public var day: String?
        public var time: String?
        public var text: String?
        public var items: [MealItemInput]?
        public init(
            mealId: String, day: String? = nil, time: String? = nil, text: String? = nil, items: [MealItemInput]? = nil
        ) {
            self.mealId = mealId
            self.day = day
            self.time = time
            self.text = text
            self.items = items
        }
    }

    public static let id = ActionID("meal.fix")
    public static let policy = ApplyPolicy.confirm(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("food.day"), .coach]
    public static let schema = Schema.object(
        properties: [
            ("mealId", RecordRules.id), ("day", RecordRules.day), ("time", MealRules.time), ("text", MealRules.text),
            ("items", MealRules.items),
        ], required: ["mealId"])
    public static let codes: [RefusalCode] = [
        .shape, .gone, .locked, .future, .unit, .amount, .changed, .long, .unknownHabit, .archived, .tooManyTags,
    ]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        let found = try await MealRules.existingCodes(i.mealId, in: journal)
        if !found.isEmpty { return found }
        guard let (_, stored, meal) = try await MealRules.existing(i.mealId, in: journal) else { return [.gone] }
        let when = MealRules.whenCodes(day: i.day ?? meal.day, time: i.time ?? meal.time, ctx: ctx)
        if !when.isEmpty { return when }
        if let items = i.items {
            let codes = MealRules.itemCodes(items)
            if !codes.isEmpty { return codes }
            let habits = try await OneEvent.codes(items.filter { !kept($0, in: meal) }, in: journal, ctx: ctx)
            if !habits.isEmpty { return habits }
        }
        return MealRules.readable(content(i, stored)) ? [] : [.long]
    }

    /// An item the meal already holds by that name keeps what it counts as; a new one is counted as given.
    static func kept(_ item: MealItemInput, in meal: Meal) -> Bool { meal.items.contains { $0.name == item.name && $0.counts != nil } }

    /// The stored meal with the change; untouched fields keep the keys a later build stored on them.
    static func content(_ i: Input, _ old: JSONObject) -> JSONObject {
        var o = old
        if let d = i.day { o["day"] = .string(d) }
        if let t = i.time { o["time"] = .string(t) }
        if let t = i.text { o["text"] = .string(t.trimmingCharacters(in: .whitespacesAndNewlines)) }
        if let items = i.items {
            // An item kept by name keeps its link to the habit entry it counts as, and its own later keys.
            let was = (old["items"]?.array ?? []).compactMap(\.object)
            o["items"] = .array(
                items.map { item in
                    var new = item.json
                    if let same = was.first(where: { $0["name"]?.string == item.name }) {
                        for (k, v) in same where new[k] == nil && k != "food" { new[k] = v }
                    }
                    return .object(new)
                })
        }
        return o
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        guard let (old, stored, meal) = try await MealRules.existing(i.mealId, in: journal) else { throw UndoGone() }
        var changed = content(i, stored)
        guard let next = Meal.read(.object(changed)) else { throw WriteRefusal.badShape }
        var change = Change(writes: [], refs: [RecordRef(.meals, old.id)], undo: [.restoreRecord(old, exists: true)])
        let at = MealCountAs.at(next, ctx: ctx)
        let moved = i.day != nil || i.time != nil ? at : nil
        let entries = try await OneEvent.entries(of: meal, in: journal)
        var still: Set<String> = []
        for (n, item) in next.items.enumerated() {
            guard let counts = item.counts, !counts.isEmpty else { continue }
            // Two servings where there was one is twice the count; 500 ml of it is still one glass.
            let was = meal.items.first { $0.name == item.name && $0.unit == item.unit }?.amount
            let counted = item.unit == .serving || item.unit == .pack
            let k = was.flatMap { counted && $0 > 0 && $0 != item.amount ? item.amount / $0 : nil }
            if let k {
                changed = MealRules.linked(
                    changed, [n: counts.map { ItemCount(habit: $0.habit, amount: ($0.amount * k * 100).rounded() / 100, entry: $0.entry) }])
            }
            for id in counts.map(\.entry) {
                still.insert(id)
                if let entry = entries.first(where: { $0.id == id }) {
                    try OneEvent.follow(entry, by: k, at: moved, sealer: sealer, in: &change)
                }
            }
        }
        OneEvent.delete(entries.filter { !still.contains($0.id) }, from: &change)
        let new = (i.items ?? []).enumerated().filter { !kept($0.element, in: meal) }
        let made = try await OneEvent.entries(new.map { ($0.offset, $0.element) }, at: at, in: journal, ctx: ctx, sealer: sealer)
        changed = MealRules.linked(changed, made.links)
        guard MealRules.readable(changed) else { throw WriteRefusal.badShape }
        change.writes += made.change.writes + [try Writes.updateRecord(.meals, id: old.id, content: changed, sealer: sealer)]
        change.refs += made.change.refs
        change.undo? += made.change.undo ?? []
        return change
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        "Changed that meal."
    }

    public static func words(_ code: RefusalCode) -> String? { MealRules.words(code) }
}

/// `meal.delete`: the meal and the entries its items count as.
public enum MealDelete: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var mealId: String
        public init(mealId: String) { self.mealId = mealId }
    }

    public static let id = ActionID("meal.delete")
    public static let policy = ApplyPolicy.confirm(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("food.day"), .coach]
    public static let schema = Schema.object(properties: [("mealId", RecordRules.id)], required: ["mealId"])
    public static let codes: [RefusalCode] = [.shape, .gone]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        try await journal.record(.meals, id: i.mealId) == nil ? [.gone] : []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        guard let old = try await journal.record(.meals, id: i.mealId) else { throw UndoGone() }
        var change = Change(
            writes: [Writes.delete(.meals, id: old.id)], refs: [RecordRef(.meals, old.id)],
            undo: old.locked ? nil : [.restoreRecord(old, exists: false)])
        if let (_, _, meal) = try await MealRules.existing(i.mealId, in: journal) {
            OneEvent.delete(try await OneEvent.entries(of: meal, in: journal), from: &change)
        }
        return change
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        guard let (_, _, meal) = try await MealRules.existing(i.mealId, in: journal) else { return "Deleted that meal." }
        let entries = try await OneEvent.entries(of: meal, in: journal)
        let habits = try await journal.habits().filter { h in entries.contains { $0.viceID == h.id } }.map(\.name)
        guard !habits.isEmpty else { return "Deleted that meal." }
        return "Deleted \(meal.text) and its \(habits.formatted(.list(type: .and))) entry."
    }

    public static func words(_ code: RefusalCode) -> String? { MealRules.words(code) }
}

/// `meal.countAs`: what a meal counts as. A habit logs one entry at the meal's time, linked by id from the first
/// item's `counts` so it is one event (`docs/fitness/one-event.md`); none stores empty counts, so the question is
/// not asked again.
public enum MealCountAs: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var mealId: String
        /// Nil: none.
        public var habitId: String?
        public init(mealId: String, habitId: String? = nil) {
            self.mealId = mealId
            self.habitId = habitId
        }
    }

    public static let id = ActionID("meal.countAs")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("food.day"), .coach]
    public static let schema = Schema.object(
        properties: [("mealId", RecordRules.id), ("habitId", .nullable(HabitRules.idSchema))], required: ["mealId"])
    public static let codes: [RefusalCode] = [.shape, .gone, .locked, .unknownHabit, .archived, .already]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        let found = try await MealRules.existingCodes(i.mealId, in: journal)
        if !found.isEmpty { return found }
        // A second habit would log a second entry and drop the first one's link.
        if let (_, _, meal) = try await MealRules.existing(i.mealId, in: journal),
            meal.items.contains(where: { !($0.counts ?? []).isEmpty })
        {
            return [.already]
        }
        guard let habitId = i.habitId else { return [] }
        return try await EntryLog.check(EntryLog.Input(habitId: habitId, quantity: 1), in: journal, ctx: ctx)
    }

    /// The meal's day at its time; with none, when it was logged for today and noon of an earlier day. Never later than now.
    static func at(_ meal: Meal, ctx: ActionContext) -> Date {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = ctx.timeZone
        let logged = Date(timeIntervalSince1970: Double(meal.atMs) / 1000)
        guard let day = DayKey(parsing: meal.day), let time = meal.time ?? (day < ctx.today ? "12:00" : nil) else {
            return min(logged, ctx.now)
        }
        let hm = time.split(separator: ":").compactMap { Int($0) }
        guard hm.count == 2 else { return min(logged, ctx.now) }
        let date = c.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: hm[0], minute: hm[1]))
        return min(date ?? logged, ctx.now)
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        guard let (old, stored, meal) = try await MealRules.existing(i.mealId, in: journal) else { throw UndoGone() }
        var writes: [DocumentWrite] = []
        var undo: [UndoStep] = []
        var refs: [RecordRef] = []
        var counts: [JSONValue] = []
        if let habitId = i.habitId {
            let entry = EntryLog.Input(habitId: habitId, quantity: 1, at: at(meal, ctx: ctx))
            let logged = try await EntryLog.apply(entry, in: journal, ctx: ctx, sealer: sealer)
            writes += logged.writes
            undo += logged.undo ?? []
            refs += logged.refs
            if let entryID = logged.refs.first?.id {
                counts = [.object(JSONObject(["habit": .string(habitId), "amount": .int(1), "entry": .string(entryID)]))]
            }
        }
        var changed = stored
        changed["items"] = .array(
            (stored["items"]?.array ?? []).enumerated().map { n, v in
                guard var o = v.object else { return v }
                o["counts"] = .array(n == 0 ? counts : [])
                o["guess"] = nil
                return .object(o)
            })
        writes.append(try Writes.updateRecord(.meals, id: old.id, content: changed, sealer: sealer))
        undo.append(.restoreRecord(old, exists: true))
        refs.append(RecordRef(.meals, old.id))
        return Change(writes: writes, refs: refs, undo: undo)
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        guard let habitId = i.habitId, let habit = try await journal.habits().first(where: { $0.id == habitId }) else {
            return "That meal counts as nothing."
        }
        return "That meal counts as one \(habit.name)."
    }

    public static func words(_ code: RefusalCode) -> String? {
        code == .unknownHabit || code == .archived ? EntryLog.words(code) : MealRules.words(code)
    }
}
