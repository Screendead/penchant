import Foundation
import Store

extension ActionArea {
    /// `kitchen.set`, `kitchen.add`, `kitchen.use`, `kitchen.edit`, `kitchen.remove`: each through `Journal.foodShelves`, each with an Undo that puts the item back as it was, by id.
    static var kitchen: ActionArea {
        ActionArea(
            actions: [KitchenAdd.self, KitchenSet.self, KitchenEdit.self, KitchenUse.self, KitchenRemove.self],
            what: [
                (KitchenAdd.id, "A kitchen item"), (KitchenSet.id, "A change to the kitchen"),
                (KitchenEdit.id, "A change to a kitchen item"), (KitchenUse.id, "Food taken from the kitchen"),
                (KitchenRemove.id, "Removing a kitchen item"),
            ])
    }
}

// MARK: The rules every kitchen action shares

/// The kitchen's bounds, its arithmetic and its writes. Items are the frozen app's `kitchenItems` documents, changed
/// key by key so keys this build does not know survive.
public enum KitchenRules {
    /// The whole kitchen, every place (the plan's 200; master's 300 held on the coach's path only).
    public static let maxItems = 200
    static let maxAdd = 40
    static let maxSet = 80
    static let maxUse = 30
    static let maxRemove = 40

    /// One item as an action gives it.
    public struct ItemInput: Codable, Sendable, Equatable {
        public var name: String
        /// Required by `kitchen.add`; `kitchen.set` gives its own.
        public var place: String?
        public var amount: Double?
        public var unit: String?
        public var opened: Bool?
        public var useBy: String?

        public init(
            name: String, place: KitchenPlace? = nil, amount: Double? = nil, unit: KitchenUnit? = nil, opened: Bool? = nil,
            useBy: String? = nil
        ) {
            self.name = name
            self.place = place?.rawValue
            self.amount = amount
            self.unit = unit?.rawValue
            self.opened = opened
            self.useBy = useBy
        }

        /// The stored item this makes, read by the frozen app's own reader; nil when it would not read.
        func item(place: String? = nil, atMs: Int64, via: KitchenVia) -> KitchenItem? {
            var o = JSONObject(["v": .int(1), "name": .string(name), "place": .string(place ?? self.place ?? "")])
            if let amount { o["amount"] = .double(amount) }
            if let unit { o["unit"] = .string(unit) }
            if opened == true { o["opened"] = .bool(true) }
            if let useBy { o["useBy"] = .string(useBy) }
            o["at"] = .int(atMs)
            o["via"] = .string(via.rawValue)
            return KitchenItem.read(o)
        }

        /// The refusal for this item's fields, or nil.
        func refusal() -> RefusalCode? {
            if (amount == nil) != (unit == nil) { return .unit }
            if let useBy, DayKey(parsing: useBy) == nil { return .day }
            return item(place: place ?? KitchenPlace.fridge.rawValue, atMs: 0, via: .person) == nil ? .name : nil
        }
    }

    static let idSchema = Schema.string(minUTF16: 1, maxUTF16: 128)
    static let nameSchema = Schema.string(minUTF16: 1, maxUTF16: 60, refusal: .name)
    static let placeSchema = Schema.string(values: ["fridge", "freezer", "cupboard"])
    static let amountSchema = Schema.number(exclusiveMinimum: 0, maximum: 100_000, refusal: .amount)
    static let unitSchema = Schema.string(values: ["g", "ml", "item"], refusal: .unit)
    static let dayKeySchema = Schema.string(pattern: Schema.dayPattern, refusal: .day)

    static func itemSchema(place: Bool) -> Schema {
        var properties: [(String, Schema)] = [("name", nameSchema)]
        if place { properties.append(("place", placeSchema)) }
        properties += [("amount", amountSchema), ("unit", unitSchema), ("opened", .boolean), ("useBy", dayKeySchema)]
        return .object(properties: properties, required: place ? ["name", "place"] : ["name"])
    }

    static func via(_ ctx: ActionContext) -> KitchenVia { ctx.via == .coach ? .coach : .person }

    // MARK: Arithmetic (`kitchen_take.dart` on master, vector 37)

    /// The item after `take` is taken (nil: all of it); nil when nothing is left (1e-9). A measured take from an item
    /// with no amount is refused before this (`no_amount`).
    public static func takeFrom(_ item: KitchenItem, take: Double?, atMs: Int64, via: KitchenVia = .coach) -> KitchenItem? {
        guard let take, let amount = item.amount else { return nil }
        let left = amount - take
        guard left > 1e-9 else { return nil }
        var out = item
        out.amount = left
        out.atMs = atMs
        out.via = via
        return out
    }

    /// `now` with `amount` of `before` put back, as of `atMs`: `before` when nothing has changed it since, the amount
    /// added when something has, and when it is gone, `before` holding what was taken. Nil when `now` holds it in
    /// another unit or with no amount, which leaves it as it is.
    public static func putBack(_ now: KitchenItem?, before: KitchenItem, amount: Double, atMs: Int64) -> KitchenItem? {
        guard let now else {
            var made = before
            made.amount = amount
            return made
        }
        guard let had = now.amount, now.unit == before.unit else { return nil }
        let total = had + amount
        if abs(total - (before.amount ?? 0)) <= 1e-9 && now.name == before.name && now.place == before.place {
            return before
        }
        var out = now
        out.amount = total
        out.atMs = atMs
        out.via = .person
        return out
    }

    // MARK: Documents

    /// `item` written over `body` key by key: the keys a kitchen item has are set or removed, every other key kept.
    static func body(_ item: KitchenItem, over body: JSONObject? = nil) -> JSONObject {
        guard var out = body else { return item.json }
        let fresh = item.json
        for key in ["name", "place", "amount", "unit", "opened", "useBy", "at", "via"] { out[key] = fresh[key] }
        if out["v"] == nil { out["v"] = .int(1) }
        return out
    }

    struct Held {
        let doc: ShelfDoc
        let item: KitchenItem
        var id: String { doc.id }
        var createdAtMs: Int64 { doc.createdAtMs ?? item.atMs }
    }

    static func held(_ shelves: any FoodShelves) async throws -> [Held] {
        try await shelves.read(.kitchenItems).compactMap { d in KitchenItem.read(d.body).map { Held(doc: d, item: $0) } }
    }

    static func held(in journal: Journal) async throws -> [Held] { try await held(journal.foodShelves()) }

    /// Reads the kitchen, works out the change and applies it; once more on a conflict. A household's change needs
    /// the server and is never queued, so offline it is refused (`not_reached`).
    static func commit(
        _ action: ActionID, in journal: Journal,
        _ make: ([Held]) throws -> (changes: [ShelfChange], undo: [ShelfUndo.Row])
    ) async throws -> Change {
        let shelves = try await journal.foodShelves()
        for attempt in 0..<2 {
            let (changes, rows) = try make(try await held(shelves))
            do {
                try await apply(changes, to: shelves, action: action.rawValue)
                return Change(writes: [], refs: [], undo: [.restoreShelves(ShelfUndo(rows: rows))])
            } catch ShelfError.conflict where attempt == 0 {
                continue
            }
        }
        throw PlanRefusal(code: .changed)
    }

    /// In a household, more documents than one transaction holds go in turn (only `kitchen.set` of a full place
    /// and its Undo get there).
    static func apply(_ changes: [ShelfChange], to shelves: any FoodShelves, action: String) async throws {
        guard !changes.isEmpty else { return }
        do {
            if shelves.home.shared {
                var rest = changes[...]
                while !rest.isEmpty {
                    let n = min(rest.count, MemoryFoodShelves.transactionDocs)
                    try await shelves.apply(Array(rest.prefix(n)), action: action)
                    rest = rest.dropFirst(n)
                }
            } else {
                try await shelves.apply(changes, action: action)
            }
        } catch ShelfError.notReached {
            throw PlanRefusal(code: .notReached)
        } catch ShelfError.locked {
            throw PlanRefusal(code: .locked)
        }
    }

    // MARK: Words

    public static func amountWords(_ v: Double, _ unit: KitchenUnit, locale: Locale) -> String {
        let f = NumberFormatter()
        f.locale = locale
        f.maximumFractionDigits = 1
        let n = f.string(from: NSNumber(value: v)) ?? "\(v)"
        switch unit {
        case .g: return "\(n) g"
        case .ml: return "\(n) ml"
        case .item: return n
        }
    }

    /// "oat milk", "oat milk and eggs", "oat milk, eggs, rice and 3 more".
    static func names(_ all: [String]) -> String {
        let shown = Array(all.prefix(3))
        let more = all.count - shown.count
        if more > 0 { return shown.joined(separator: ", ") + " and \(more) more" }
        if shown.count <= 1 { return shown.first ?? "" }
        return shown.dropLast().joined(separator: ", ") + " and " + shown.last!
    }

    static func place(_ p: KitchenPlace) -> String {
        switch p {
        case .fridge: "fridge"
        case .freezer: "freezer"
        case .cupboard: "cupboard"
        }
    }

    static func common(_ code: RefusalCode) -> String? {
        switch code {
        case .shape: "That can't be saved as it is."
        case .long: "That's too long to save."
        case .locked: "The kitchen can't be opened on this phone yet."
        case .amount: "An amount is more than 0 and at most 100,000."
        case .name: "A kitchen item needs a name of up to 60 letters."
        case .unit: "An amount needs its unit: g, ml or items."
        case .day: "That use-by isn't a real date."
        case .noItem: "That isn't in the kitchen any more."
        case .kitchenFull: "The kitchen holds 200 items; remove some first."
        case .noAmount: "That item has no amount to take from. Use all of it, or set an amount first."
        case .notReached: "The shared kitchen needs a connection to change. Nothing was changed."
        case .changed: "The kitchen changed on the other phone at the same moment. Try it again."
        default: nil
        }
    }

    static let codes: [RefusalCode] = [.shape, .long, .locked, .amount, .notReached, .changed]
}

/// Ids minted once and handed out again in the same order after `rewind`, so a retry after a conflict makes the
/// same documents.
final class MintedIDs: @unchecked Sendable {
    private let lock = NSLock()
    private let mint: @Sendable () -> String
    private var minted: [String] = []
    private var at = 0

    init(_ mint: @escaping @Sendable () -> String) { self.mint = mint }

    func next() -> String {
        lock.withLock {
            if at == minted.count { minted.append(mint()) }
            defer { at += 1 }
            return minted[at]
        }
    }

    func rewind() { lock.withLock { at = 0 } }
}

// MARK: Undo

/// Food shelf documents back as an action found them, by id. A `restore` row first checks the document is still as
/// the action left it; a `putBack` row (a take) adds the amount back to whatever is there, as master's `putBack` does.
public struct ShelfUndo: Equatable, Sendable {
    public enum Row: Equatable, Sendable {
        /// `was` nil: the action made it, so Undo deletes it. `left` nil: the action deleted it.
        case restore(FoodShelf, id: String, was: JSONObject?, createdAtMs: Int64, left: JSONObject?)
        /// `amount` of the kitchen item `before` was taken.
        case putBack(id: String, before: JSONObject, createdAtMs: Int64, amount: Double)
    }

    public var rows: [Row]

    func stillAsLeft(in journal: Journal) async throws -> Bool {
        let shelves = try await journal.foodShelves()
        for case .restore(let shelf, let id, _, _, let left) in rows {
            if !Self.same(try await shelves.doc(shelf, id: id)?.body, left) { return false }
        }
        return true
    }

    func restore(in journal: Journal, ctx: ActionContext) async throws {
        let shelves = try await journal.foodShelves()
        let atMs = PlanRules.ms(ctx.now)
        for attempt in 0..<2 {
            var changes: [ShelfChange] = []
            for row in rows {
                switch row {
                case .restore(let shelf, let id, let was, let createdAtMs, _):
                    let now = try await shelves.doc(shelf, id: id)
                    if let was {
                        changes.append(.put(shelf, id: id, body: was, basedOn: now?.rev, createdAtMs: createdAtMs))
                    } else if let now {
                        changes.append(.delete(shelf, id: id, basedOn: now.rev))
                    }
                case .putBack(let id, let beforeBody, let createdAtMs, let amount):
                    guard let before = KitchenItem.read(beforeBody) else { continue }
                    let now = try await shelves.doc(.kitchenItems, id: id)
                    let current = now.flatMap { KitchenItem.read($0.body) }
                    if now != nil && current == nil { continue }
                    guard let back = KitchenRules.putBack(current, before: before, amount: amount, atMs: atMs) else { continue }
                    let body = back == before ? beforeBody : KitchenRules.body(back, over: now?.body ?? beforeBody)
                    changes.append(.put(.kitchenItems, id: id, body: body, basedOn: now?.rev, createdAtMs: createdAtMs))
                }
            }
            do {
                try await KitchenRules.apply(changes, to: shelves, action: UndoAction.id.rawValue)
                return
            } catch ShelfError.conflict where attempt == 0 {
                continue
            }
        }
        throw PlanRefusal(code: .changed)
    }

    /// Equal as values: key order ignored, and 2 equal to 2.0, since a document read back may differ in both.
    static func same(_ a: JSONObject?, _ b: JSONObject?) -> Bool {
        switch (a, b) {
        case (nil, nil): true
        case (let a?, let b?): same(.object(a), .object(b))
        default: false
        }
    }

    static func same(_ a: JSONValue, _ b: JSONValue) -> Bool {
        switch (a, b) {
        case (.object(let x), .object(let y)):
            return x.count == y.count && x.allSatisfy { k, v in y[k].map { same(v, $0) } ?? false }
        case (.array(let x), .array(let y)):
            return x.count == y.count && zip(x, y).allSatisfy { same($0, $1) }
        default:
            if let x = a.number, let y = b.number { return x == y }
            return a == b
        }
    }
}

// MARK: kitchen.add

/// `kitchen.add`: items into the kitchen. One of the same name already in that place is topped up (same unit) or
/// given the new amount, as the frozen app's coach does; anything else is a new item.
public enum KitchenAdd: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var items: [KitchenRules.ItemInput]
        public init(items: [KitchenRules.ItemInput]) { self.items = items }
    }

    public static let id = ActionID("kitchen.add")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("food.kitchen"), .route("kitchenItem"), .coach]
    public static let schema = Schema.object(
        properties: [("items", .array(items: KitchenRules.itemSchema(place: true), maxItems: KitchenRules.maxAdd))],
        required: ["items"])
    public static let codes: [RefusalCode] = KitchenRules.codes + [.name, .unit, .day, .kitchenFull]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        if i.items.isEmpty { return [.shape] }
        if let r = i.items.lazy.compactMap({ $0.refusal() }).first { return [r] }
        let held = try await KitchenRules.held(in: journal)
        return plan(i, held, ctx: ctx, mint: { UUID().uuidString }).count > KitchenRules.maxItems ? [.kitchenFull] : []
    }

    /// How many items the kitchen holds after `i`, and each item it makes or changes with the document it had.
    static func plan(_ i: Input, _ held: [KitchenRules.Held], ctx: ActionContext, mint: () -> String)
        -> (count: Int, made: [(id: String, item: KitchenItem, was: KitchenRules.Held?)])
    {
        let atMs = PlanRules.ms(ctx.now)
        var items: [(id: String, item: KitchenItem, was: KitchenRules.Held?)] = held.map { ($0.id, $0.item, $0) }
        var made: [String] = []
        for e in i.items {
            guard let new = e.item(atMs: atMs, via: KitchenRules.via(ctx)) else { continue }
            if let n = items.firstIndex(where: { $0.item.place == new.place && sameName($0.item.name) == sameName(new.name) }) {
                var had = items[n].item
                if let a = had.amount, let b = new.amount, had.unit == new.unit {
                    had.amount = a + b
                } else if new.amount != nil {
                    had.amount = new.amount
                    had.unit = new.unit
                }
                if new.opened { had.opened = true }
                if new.useBy != nil { had.useBy = new.useBy }
                had.atMs = atMs
                had.via = new.via
                items[n].item = had
                if !made.contains(items[n].id) { made.append(items[n].id) }
            } else {
                let id = mint()
                items.append((id, new, nil))
                made.append(id)
            }
        }
        return (items.count, made.compactMap { id in items.first { $0.id == id } })
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        let ids = MintedIDs(ctx.newID)
        let nowMs = PlanRules.ms(ctx.now)
        return try await KitchenRules.commit(id, in: journal) { held in
            ids.rewind()
            let (count, made) = plan(i, held, ctx: ctx, mint: ids.next)
            if count > KitchenRules.maxItems { throw PlanRefusal(code: .kitchenFull) }
            var changes: [ShelfChange] = []
            var rows: [ShelfUndo.Row] = []
            for m in made {
                let body = KitchenRules.body(m.item, over: m.was?.doc.body)
                let createdAtMs = m.was?.createdAtMs ?? nowMs
                changes.append(.put(.kitchenItems, id: m.id, body: body, basedOn: m.was?.doc.rev, createdAtMs: createdAtMs))
                rows.append(.restore(.kitchenItems, id: m.id, was: m.was?.doc.body, createdAtMs: createdAtMs, left: body))
            }
            return (changes, rows)
        }
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        let places = Set(i.items.compactMap { $0.place.flatMap(KitchenPlace.init(rawValue:)) })
        let names = KitchenRules.names(i.items.map { $0.name.split(whereSeparator: \.isWhitespace).joined(separator: " ") })
        if places.count == 1, let p = places.first { return "Added \(names) to the \(KitchenRules.place(p))." }
        return "Added \(names) to the kitchen."
    }

    public static func words(_ code: RefusalCode) -> String? { KitchenRules.common(code) }
}

// MARK: kitchen.set

/// `kitchen.set`: one place's items replaced (what a shelf holds, as the coach was told it).
public enum KitchenSet: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var place: String
        public var items: [KitchenRules.ItemInput]
        public init(place: KitchenPlace, items: [KitchenRules.ItemInput]) {
            self.place = place.rawValue
            self.items = items
        }
    }

    public static let id = ActionID("kitchen.set")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("food.kitchen"), .coach]
    public static let schema = Schema.object(
        properties: [
            ("place", KitchenRules.placeSchema),
            ("items", .array(items: KitchenRules.itemSchema(place: false), maxItems: KitchenRules.maxSet)),
        ],
        required: ["place", "items"])
    public static let codes: [RefusalCode] = KitchenRules.codes + [.name, .unit, .day, .kitchenFull]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        guard KitchenPlace(rawValue: i.place) != nil else { return [.shape] }
        for var e in i.items {
            e.place = i.place
            if let r = e.refusal() { return [r] }
        }
        let held = try await KitchenRules.held(in: journal)
        let after = held.filter { $0.item.place.rawValue != i.place }.count + i.items.count
        return after > KitchenRules.maxItems ? [.kitchenFull] : []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        let atMs = PlanRules.ms(ctx.now)
        let ids = MintedIDs(ctx.newID)
        return try await KitchenRules.commit(id, in: journal) { held in
            ids.rewind()
            let gone = held.filter { $0.item.place.rawValue == i.place }
            if held.count - gone.count + i.items.count > KitchenRules.maxItems { throw PlanRefusal(code: .kitchenFull) }
            var changes: [ShelfChange] = []
            var rows: [ShelfUndo.Row] = []
            for h in gone {
                changes.append(.delete(.kitchenItems, id: h.id, basedOn: h.doc.rev))
                rows.append(.restore(.kitchenItems, id: h.id, was: h.doc.body, createdAtMs: h.createdAtMs, left: nil))
            }
            for e in i.items {
                guard let item = e.item(place: i.place, atMs: atMs, via: KitchenRules.via(ctx)) else { continue }
                let id = ids.next()
                let body = item.json
                changes.append(.put(.kitchenItems, id: id, body: body, basedOn: nil, createdAtMs: atMs))
                rows.append(.restore(.kitchenItems, id: id, was: nil, createdAtMs: atMs, left: body))
            }
            return (changes, rows)
        }
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        let p = KitchenPlace(rawValue: i.place).map(KitchenRules.place) ?? "kitchen"
        let place = p.prefix(1).uppercased() + p.dropFirst()
        return i.items.isEmpty ? "\(place) emptied." : "\(place) now holds \(KitchenRules.names(i.items.map(\.name)))."
    }

    public static func words(_ code: RefusalCode) -> String? { KitchenRules.common(code) }
}

// MARK: kitchen.edit

/// `kitchen.edit`: one item corrected. `amount` and `unit` are set or cleared together.
public enum KitchenEdit: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var itemId: String
        public var name: String?
        public var place: String?
        public var amount: Patch<Double> = .keep
        public var unit: Patch<String> = .keep
        public var opened: Bool?
        public var useBy: Patch<String> = .keep

        public init(itemId: String) { self.itemId = itemId }

        enum CodingKeys: String, CodingKey { case itemId, name, place, amount, unit, opened, useBy }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            itemId = try c.decode(String.self, forKey: .itemId)
            name = try c.decodeIfPresent(String.self, forKey: .name)
            place = try c.decodeIfPresent(String.self, forKey: .place)
            amount = try c.patch(.amount)
            unit = try c.patch(.unit)
            opened = try c.decodeIfPresent(Bool.self, forKey: .opened)
            useBy = try c.patch(.useBy)
        }

        public func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(itemId, forKey: .itemId)
            try c.encodeIfPresent(name, forKey: .name)
            try c.encodeIfPresent(place, forKey: .place)
            try c.patch(amount, .amount)
            try c.patch(unit, .unit)
            try c.encodeIfPresent(opened, forKey: .opened)
            try c.patch(useBy, .useBy)
        }

        /// `item` with this edit, as an action's item input.
        func input(over item: KitchenItem) -> KitchenRules.ItemInput {
            var e = KitchenRules.ItemInput(name: name ?? item.name)
            e.place = place ?? item.place.rawValue
            e.amount = amount.applied(to: item.amount)
            e.unit = unit.applied(to: item.unit?.rawValue)
            e.opened = opened ?? item.opened
            e.useBy = useBy.applied(to: item.useBy)
            return e
        }
    }

    public static let id = ActionID("kitchen.edit")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("kitchenItem"), .coach]
    public static let schema = Schema.object(
        properties: [
            ("itemId", KitchenRules.idSchema), ("name", KitchenRules.nameSchema), ("place", KitchenRules.placeSchema),
            ("amount", .nullable(KitchenRules.amountSchema)), ("unit", .nullable(KitchenRules.unitSchema)),
            ("opened", .boolean), ("useBy", .nullable(KitchenRules.dayKeySchema)),
        ],
        required: ["itemId"])
    public static let codes: [RefusalCode] = KitchenRules.codes + [.name, .unit, .day, .noItem]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        guard let had = try await KitchenRules.held(in: journal).first(where: { $0.id == i.itemId }) else { return [.noItem] }
        return i.input(over: had.item).refusal().map { [$0] } ?? []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        let atMs = PlanRules.ms(ctx.now)
        return try await KitchenRules.commit(id, in: journal) { held in
            guard let had = held.first(where: { $0.id == i.itemId }) else { throw PlanRefusal(code: .noItem) }
            guard let item = i.input(over: had.item).item(atMs: atMs, via: KitchenRules.via(ctx)) else {
                throw PlanRefusal(code: .shape)
            }
            let body = KitchenRules.body(item, over: had.doc.body)
            return (
                [.put(.kitchenItems, id: had.id, body: body, basedOn: had.doc.rev, createdAtMs: had.createdAtMs)],
                [.restore(.kitchenItems, id: had.id, was: had.doc.body, createdAtMs: had.createdAtMs, left: body)]
            )
        }
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        let had = try await KitchenRules.held(in: journal).first { $0.id == i.itemId }
        return "Changed \(i.name ?? had?.item.name ?? "the item")."
    }

    public static func words(_ code: RefusalCode) -> String? { KitchenRules.common(code) }
}

// MARK: kitchen.use

/// `kitchen.use`: amounts taken out of items (none given: all of it), by talk or by cooking. Undo puts each take
/// back as master's `putBack` does.
public enum KitchenUse: Action {
    public struct Take: Codable, Sendable, Equatable {
        public var itemId: String
        /// Nil: all of it.
        public var amount: Double?
        public init(itemId: String, amount: Double? = nil) {
            self.itemId = itemId
            self.amount = amount
        }
    }

    public struct Input: Codable, Sendable, Equatable {
        public var items: [Take]
        public init(items: [Take]) { self.items = items }
    }

    public static let id = ActionID("kitchen.use")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("kitchenItem"), .coach]
    public static let schema = Schema.object(
        properties: [
            (
                "items",
                .array(
                    items: .object(
                        properties: [("itemId", KitchenRules.idSchema), ("amount", KitchenRules.amountSchema)],
                        required: ["itemId"]),
                    maxItems: KitchenRules.maxUse)
            )
        ],
        required: ["items"])
    public static let codes: [RefusalCode] = KitchenRules.codes + [.noItem, .noAmount]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        if i.items.isEmpty { return [.shape] }
        let held = try await KitchenRules.held(in: journal)
        for t in i.items {
            guard let h = held.first(where: { $0.id == t.itemId }) else { return [.noItem] }
            if t.amount != nil && h.item.amount == nil { return [.noAmount] }
        }
        return []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        let atMs = PlanRules.ms(ctx.now)
        return try await KitchenRules.commit(id, in: journal) { held in
            var now: [String: (had: KitchenRules.Held, left: KitchenItem?)] = [:]
            var order: [String] = []
            var took: [String: Double] = [:]
            for t in i.items {
                if now[t.itemId] == nil {
                    guard let h = held.first(where: { $0.id == t.itemId }) else { throw PlanRefusal(code: .noItem) }
                    now[t.itemId] = (h, h.item)
                    order.append(t.itemId)
                }
                guard let item = now[t.itemId]?.left else { throw PlanRefusal(code: .noItem) }
                if t.amount != nil && item.amount == nil { throw PlanRefusal(code: .noAmount) }
                let left = KitchenRules.takeFrom(item, take: t.amount, atMs: atMs, via: KitchenRules.via(ctx))
                took[t.itemId, default: 0] += (item.amount ?? 0) - (left?.amount ?? 0)
                now[t.itemId]?.left = left
            }
            var changes: [ShelfChange] = []
            var rows: [ShelfUndo.Row] = []
            for id in order {
                guard let (h, left) = now[id] else { continue }
                if let left {
                    let body = KitchenRules.body(left, over: h.doc.body)
                    changes.append(.put(.kitchenItems, id: id, body: body, basedOn: h.doc.rev, createdAtMs: h.createdAtMs))
                } else {
                    changes.append(.delete(.kitchenItems, id: id, basedOn: h.doc.rev))
                }
                if h.item.amount == nil {
                    rows.append(.restore(.kitchenItems, id: id, was: h.doc.body, createdAtMs: h.createdAtMs, left: nil))
                } else {
                    rows.append(.putBack(id: id, before: h.doc.body, createdAtMs: h.createdAtMs, amount: took[id] ?? 0))
                }
            }
            return (changes, rows)
        }
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        let held = try await KitchenRules.held(in: journal)
        let parts: [String] = i.items.compactMap { t in
            guard let h = held.first(where: { $0.id == t.itemId }) else { return nil }
            guard let a = t.amount, let unit = h.item.unit, let total = h.item.amount, total - a > 1e-9 else {
                return "all the \(h.item.name)"
            }
            let n = KitchenRules.amountWords(a, unit, locale: ctx.locale)
            return unit == .item ? "\(n) of the \(h.item.name)" : "\(n) of \(h.item.name)"
        }
        return "Used \(KitchenRules.names(parts))."
    }

    public static func words(_ code: RefusalCode) -> String? { KitchenRules.common(code) }
}

// MARK: kitchen.remove

/// `kitchen.remove`: items taken out of the kitchen whole.
public enum KitchenRemove: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var itemIds: [String]
        public init(itemIds: [String]) { self.itemIds = itemIds }
    }

    public static let id = ActionID("kitchen.remove")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("kitchenItem"), .coach]
    public static let schema = Schema.object(
        properties: [("itemIds", .array(items: KitchenRules.idSchema, maxItems: KitchenRules.maxRemove))],
        required: ["itemIds"])
    public static let codes: [RefusalCode] = KitchenRules.codes + [.noItem]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        if i.itemIds.isEmpty { return [.shape] }
        let held = Set(try await KitchenRules.held(in: journal).map(\.id))
        return i.itemIds.allSatisfy(held.contains) ? [] : [.noItem]
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        try await KitchenRules.commit(id, in: journal) { held in
            var changes: [ShelfChange] = []
            var rows: [ShelfUndo.Row] = []
            var seen = Set<String>()
            for id in i.itemIds where seen.insert(id).inserted {
                guard let h = held.first(where: { $0.id == id }) else { throw PlanRefusal(code: .noItem) }
                changes.append(.delete(.kitchenItems, id: id, basedOn: h.doc.rev))
                rows.append(.restore(.kitchenItems, id: id, was: h.doc.body, createdAtMs: h.createdAtMs, left: nil))
            }
            return (changes, rows)
        }
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        let held = try await KitchenRules.held(in: journal)
        return "Removed \(KitchenRules.names(i.itemIds.compactMap { id in held.first { $0.id == id }?.item.name }))."
    }

    public static func words(_ code: RefusalCode) -> String? { KitchenRules.common(code) }
}
