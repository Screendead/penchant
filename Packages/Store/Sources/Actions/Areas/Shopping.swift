import Foundation
import Store

extension ActionArea {
    /// `shopping.add`, `shopping.tick`, `shopping.untick`, `shopping.remove`, `spend.log` and `spend.delete`: ticks are
    /// a field-only update of the plan's `ticks`, never a plan rewrite. UI-only until the coach's food tools land
    /// with their server side; Undo is the page's own inverse action, since an undo step cannot name a shelf yet.
    static var shopping: ActionArea {
        ActionArea(
            actions: [ShoppingAdd.self, ShoppingTick.self, ShoppingUntick.self, ShoppingRemove.self, ShoppingSetShop.self, SpendLog.self, SpendDelete.self],
            what: [
                (ShoppingAdd.id, "A shopping line"), (ShoppingTick.id, "A tick on the shopping list"),
                (ShoppingUntick.id, "Unticking a shopping line"), (ShoppingRemove.id, "Removing a shopping line"),
                (ShoppingSetShop.id, "Your supermarket"), (SpendLog.id, "A shop"), (SpendDelete.id, "Deleting a shop"),
            ])
    }
}

/// The frozen app's tick rules (`shopping_ticks.dart`) on the stored JSON, so keys this build does not know survive.
enum ShoppingRules {
    static let maxTicks = 400
    static let maxPending = 200
    /// The rules take a 64 KiB envelope; padding adds a 4-byte length.
    static let maxTicksBytes = 65536 - 4
    static let maxKitchenAmount = 100_000.0

    static let name = Schema.string(minUTF16: 1, maxUTF16: ShoppingExtra.maxName, refusal: .name)
    static let unit = Schema.string(values: ["g", "ml", "item"], refusal: .unit)
    static let amount = Schema.number(exclusiveMinimum: 0, maximum: maxKitchenAmount, refusal: .amount)
    static let id = Schema.string(minUTF16: 1, maxUTF16: 80)

    static func ms(_ d: Date) -> Int64 { Int64((d.timeIntervalSince1970 * 1000).rounded(.down)) }

    static func sameName(_ s: String) -> String { s.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased() }

    static func collapsed(_ s: String) -> String { s.split(whereSeparator: \.isWhitespace).joined(separator: " ") }

    static func number(_ v: Double) -> JSONValue { .double(v) }

    /// The plan's ticks as stored when they belong to the plan set at `planAt`; else fresh ones that carry the
    /// kitchen changes still waiting.
    static func ticks(of plan: ShelfDoc) -> JSONObject? {
        guard case .int(let planAt)? = plan.body["at"] else { return nil }
        let stored = plan.ticks
        if let stored, case .int(let at)? = stored["planAt"], at == planAt, stored["lines"]?.object != nil { return stored }
        var fresh = JSONObject(["v": .int(1), "planAt": .int(planAt), "lines": .object(JSONObject())])
        if let pending = stored?["pending"]?.array, !pending.isEmpty { fresh["pending"] = .array(pending) }
        return fresh
    }

    static func fits(_ ticks: JSONObject) -> Bool {
        (ticks["lines"]?.object?.count ?? 0) <= maxTicks && (ticks["pending"]?.array?.count ?? 0) <= maxPending
            && JSON.encode(JSONValue.object(ticks)).count <= maxTicksBytes
    }

    static func setLine(_ ticks: inout JSONObject, _ key: String, _ tick: JSONObject?) {
        var lines = ticks["lines"]?.object ?? JSONObject()
        lines[key] = tick.map(JSONValue.object)
        ticks["lines"] = .object(lines)
    }

    static func addPending(_ ticks: inout JSONObject, _ change: JSONObject) {
        ticks["pending"] = .array((ticks["pending"]?.array ?? []) + [.object(change)])
    }

    /// `PendingKitchen.newId`: twelve characters, random, so the ledger of applied changes can tell this one apart.
    static func pendingID() -> String {
        let a = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789")
        var g = SystemRandomNumberGenerator()
        return String((0..<12).map { _ in a[Int(g.next(upperBound: UInt64(a.count)))] })
    }

    static func tickJSON(item: String, added: Double?, unit: String?) -> JSONObject {
        var o = JSONObject(["item": .string(item)])
        if let added, let unit {
            o["added"] = number(added)
            o["unit"] = .string(unit)
        }
        return o
    }

    /// A kitchen item's body with its amount set (nil: unmeasured kept as it is), stamped by the person now. Only the
    /// keys this changes are touched.
    static func stamped(_ body: JSONObject, amount: Double?, now: Date) -> JSONObject {
        var o = body
        if let amount { o["amount"] = number(amount) }
        o["at"] = .int(ms(now))
        o["via"] = .string(KitchenVia.person.rawValue)
        return o
    }

    /// `tickInto`: into the item already holding `name` in `unit` when it stays within the cap, else a new item in
    /// the place `name` is kept, or the cupboard.
    static func tickInto(_ kitchen: [ShelfDoc], name: String, amount: Double?, unit: String?, newID: String, now: Date)
        -> (doc: ShelfDoc?, id: String, body: JSONObject, tick: JSONObject)
    {
        let same = kitchen.filter { KitchenItem.read($0.body).map { sameName($0.name) == sameName(name) } ?? false }
        if let amount, let unit {
            for doc in same {
                guard let item = KitchenItem.read(doc.body), item.unit?.rawValue == unit, let had = item.amount else { continue }
                let total = had + amount
                if total > maxKitchenAmount { break }
                return (doc, doc.id, stamped(doc.body, amount: total, now: now), tickJSON(item: doc.id, added: amount, unit: unit))
            }
        }
        let place = same.first.flatMap { KitchenItem.read($0.body)?.place } ?? .cupboard
        var o = JSONObject(["v": .int(1), "name": .string(name), "place": .string(place.rawValue)])
        if let amount, let unit {
            o["amount"] = number(amount)
            o["unit"] = .string(unit)
        }
        o["at"] = .int(ms(now))
        o["via"] = .string(KitchenVia.person.rawValue)
        return (nil, newID, o, tickJSON(item: newID, added: amount, unit: amount == nil ? nil : unit))
    }

    /// The shelf document of lines added by hand, and its fixed id in this home.
    static func extrasDoc(_ shelves: any FoodShelves) async throws -> (doc: ShelfDoc?, id: String) {
        guard let id = FoodShelf.shopping.path(in: shelves.home)?.fixedID else { throw ShelfError.noShelf }
        return (try await shelves.doc(.shopping, id: id), id)
    }

    /// The extras body with `change` made to the line `id`'s object (nil removes it); unknown keys kept.
    static func editLine(_ body: JSONObject, id: String, _ change: (inout JSONObject) -> Bool) -> JSONObject {
        var o = body
        var lines: [JSONValue] = []
        for line in body["lines"]?.array ?? [] {
            guard var l = line.object, l["id"]?.string == id else {
                lines.append(line)
                continue
            }
            if change(&l) { lines.append(.object(l)) }
        }
        o["lines"] = .array(lines)
        return o
    }

    static func hasLine(_ doc: ShelfDoc?, _ id: String) -> JSONObject? {
        doc?.body["lines"]?.array?.compactMap(\.object).first { $0["id"]?.string == id }
    }

    static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .shape: "That isn't a shopping line Penchant can save."
        case .name: "A shopping line needs a name of up to 100 characters."
        case .unit: "A shopping line's amount is in g, ml or a count."
        case .amount: "That amount is out of range."
        case .gone: "That's no longer on the list."
        case .already: "That's already done."
        case .fits: "The list is full. Untick or remove a line first."
        case .long: "That line is too long to save."
        case .locked: "The list can't be opened on this phone yet."
        default: nil
        }
    }
}

/// `shopping.add {name, amount?, unit?}`: a line added by hand, kept apart from the plan.
public enum ShoppingAdd: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var name: String
        public var amount: Double?
        public var unit: String?
        /// The line's id when Undo puts a removed line back; a new line mints one.
        public var id: String?
        public init(name: String, amount: Double? = nil, unit: String? = nil, id: String? = nil) {
            self.name = name
            self.amount = amount
            self.unit = unit
            self.id = id
        }
    }

    public static let id = ActionID("shopping.add")
    public static let policy = ApplyPolicy.now(undo: 0)
    public static let entryPoints: [EntryPoint] = [.route("food.shopping"), .coach]
    public static let schema = Schema.object(
        properties: [
            ("name", ShoppingRules.name), ("amount", ShoppingRules.amount), ("unit", ShoppingRules.unit),
            ("id", .string(minUTF16: 1, maxUTF16: 40)),
        ], required: ["name"])
    public static let codes: [RefusalCode] = [.shape, .name, .unit, .amount, .fits, .already, .long, .locked]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        let name = ShoppingRules.collapsed(i.name)
        if name.isEmpty || name.utf16.count > ShoppingExtra.maxName { return [.name] }
        if (i.amount == nil) != (i.unit == nil) { return [.amount] }
        let (doc, _) = try await ShoppingRules.extrasDoc(try await journal.foodShelves())
        if (doc?.body["lines"]?.array?.count ?? 0) >= ShoppingExtras.maxLines { return [.fits] }
        if let id = i.id, ShoppingRules.hasLine(doc, id) != nil { return [.already] }
        return []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        let shelves = try await journal.foodShelves()
        let (doc, docID) = try await ShoppingRules.extrasDoc(shelves)
        var line = JSONObject(["id": .string(i.id ?? ctx.newID()), "name": .string(ShoppingRules.collapsed(i.name))])
        if let amount = i.amount, let unit = i.unit {
            line["amount"] = .double(amount)
            line["unit"] = .string(unit)
        }
        line["at"] = .int(ShoppingRules.ms(ctx.now))
        var body = doc?.body ?? JSONObject(["v": .int(1), "lines": .array([])])
        body["lines"] = .array((body["lines"]?.array ?? []) + [.object(line)])
        try await shelves.apply(
            [.put(.shopping, id: docID, body: body, basedOn: doc?.rev, createdAtMs: ShoppingRules.ms(ctx.now))], action: id.rawValue)
        return Change(writes: [], refs: [], undo: nil)
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        "Added \(ShoppingRules.collapsed(i.name))."
    }

    public static func words(_ code: RefusalCode) -> String? { ShoppingRules.words(code) }
}

/// `shopping.remove {id}`: a line added by hand taken off the list.
public enum ShoppingRemove: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var id: String
        public init(id: String) { self.id = id }
    }

    public static let id = ActionID("shopping.remove")
    public static let policy = ApplyPolicy.now(undo: 0)
    public static let entryPoints: [EntryPoint] = [.route("food.shopping"), .coach]
    public static let schema = Schema.object(properties: [("id", .string(minUTF16: 1, maxUTF16: 40))], required: ["id"])
    public static let codes: [RefusalCode] = [.shape, .gone, .long, .locked, .amount]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        let (doc, _) = try await ShoppingRules.extrasDoc(try await journal.foodShelves())
        return ShoppingRules.hasLine(doc, i.id) == nil ? [.gone] : []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        let shelves = try await journal.foodShelves()
        let (doc, docID) = try await ShoppingRules.extrasDoc(shelves)
        guard let doc else { throw ShelfError.conflict }
        let body = ShoppingRules.editLine(doc.body, id: i.id) { _ in false }
        try await shelves.apply([.put(.shopping, id: docID, body: body, basedOn: doc.rev, createdAtMs: 0)], action: id.rawValue)
        return Change(writes: [], refs: [], undo: nil)
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        let doc = try? await ShoppingRules.extrasDoc(try await journal.foodShelves()).doc
        return "Removed \(ShoppingRules.hasLine(doc, i.id)?["name"]?.string ?? "the line")."
    }

    public static func words(_ code: RefusalCode) -> String? { ShoppingRules.words(code) }
}

/// What a tick names: a line of the plan's list by its key, with what the list says the tick adds to the kitchen
/// (`ShoppingLine.tickAmount` and the measure's kitchen unit), or a line added by hand by its id (`planId` nil).
public struct ShoppingTickInput: Codable, Sendable, Equatable {
    public var line: String
    public var planId: String?
    public var name: String?
    public var amount: Double?
    public var unit: String?
    public init(line: String, planId: String? = nil, name: String? = nil, amount: Double? = nil, unit: String? = nil) {
        self.line = line
        self.planId = planId
        self.name = name
        self.amount = amount
        self.unit = unit
    }

    static let schema = Schema.object(
        properties: [
            ("line", ShoppingRules.id), ("planId", .string(minUTF16: 1, maxUTF16: 128)), ("name", ShoppingRules.name),
            ("amount", ShoppingRules.amount), ("unit", ShoppingRules.unit),
        ], required: ["line"])
}

/// `shopping.tick`: the line bought. A plan line goes into the kitchen as master's `tickInto` puts it, and its tick
/// is written to the plan's `ticks` alone; in a household the kitchen change waits in the ticks' `pending` for the
/// transaction that applies it. A line added by hand is only marked.
public enum ShoppingTick: Action {
    public typealias Input = ShoppingTickInput

    public static let id = ActionID("shopping.tick")
    public static let policy = ApplyPolicy.now(undo: 0)
    public static let entryPoints: [EntryPoint] = [.route("food.shopping"), .coach]
    public static let schema = ShoppingTickInput.schema
    public static let codes: [RefusalCode] = [.shape, .name, .unit, .amount, .gone, .already, .fits, .long, .locked]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        let shelves = try await journal.foodShelves()
        guard let planID = i.planId else {
            let line = ShoppingRules.hasLine(try await ShoppingRules.extrasDoc(shelves).doc, i.line)
            guard let line else { return [.gone] }
            return line["ticked"] == nil ? [] : [.already]
        }
        guard i.name != nil else { return [.name] }
        if (i.amount == nil) != (i.unit == nil) { return [.amount] }
        guard let plan = try await shelves.doc(.mealPlans, id: planID), let ticks = ShoppingRules.ticks(of: plan) else {
            return [.gone]
        }
        if ticks["lines"]?.object?[i.line] != nil { return [.already] }
        return []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        let shelves = try await journal.foodShelves()
        guard let planID = i.planId, let name = i.name else {
            let (doc, docID) = try await ShoppingRules.extrasDoc(shelves)
            guard let doc else { throw ShelfError.conflict }
            let body = ShoppingRules.editLine(doc.body, id: i.line) { l in
                l["ticked"] = .int(ShoppingRules.ms(ctx.now))
                return true
            }
            try await shelves.apply([.put(.shopping, id: docID, body: body, basedOn: doc.rev, createdAtMs: 0)], action: id.rawValue)
            return Change(writes: [], refs: [], undo: nil)
        }
        guard let plan = try await shelves.doc(.mealPlans, id: planID), var ticks = ShoppingRules.ticks(of: plan) else {
            throw ShelfError.conflict
        }
        let kitchen = try await shelves.read(.kitchenItems)
        let t = ShoppingRules.tickInto(kitchen, name: name, amount: i.amount, unit: i.unit, newID: ctx.newID(), now: ctx.now)
        ShoppingRules.setLine(&ticks, i.line, t.tick)
        if shelves.home.shared {
            var change = JSONObject([
                "id": .string(ShoppingRules.pendingID()), "item": .string(t.id), "take": .bool(false),
                "name": .string(t.body["name"]?.string ?? name), "place": .string(t.body["place"]?.string ?? "cupboard"),
            ])
            if let added = t.tick["added"], let unit = t.tick["unit"] {
                change["added"] = added
                change["unit"] = unit
            }
            ShoppingRules.addPending(&ticks, change)
            guard ShoppingRules.fits(ticks) else { throw TicksFull() }
        } else {
            guard ShoppingRules.fits(ticks) else { throw TicksFull() }
            try await shelves.apply(
                [.put(.kitchenItems, id: t.id, body: t.body, basedOn: t.doc?.rev, createdAtMs: t.doc?.createdAtMs ?? ShoppingRules.ms(ctx.now))],
                action: id.rawValue)
        }
        try await shelves.putTicks(planID: planID, ticks, action: id.rawValue)
        return Change(writes: [], refs: [], undo: nil)
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        if let name = i.name { return "Ticked \(name)." }
        let doc = try? await ShoppingRules.extrasDoc(try await journal.foodShelves()).doc
        return "Ticked \(ShoppingRules.hasLine(doc, i.line)?["name"]?.string ?? "the line")."
    }

    public static func words(_ code: RefusalCode) -> String? { ShoppingRules.words(code) }
}

struct TicksFull: Error {}

/// `shopping.untick`: the tick taken back, and what it put in the kitchen taken out again (master's `untickedItem`);
/// an item changed to another unit since is left as it is.
public enum ShoppingUntick: Action {
    public typealias Input = ShoppingTickInput

    public static let id = ActionID("shopping.untick")
    public static let policy = ApplyPolicy.now(undo: 0)
    public static let entryPoints: [EntryPoint] = [.route("food.shopping"), .coach]
    public static let schema = ShoppingTickInput.schema
    public static let codes: [RefusalCode] = [.shape, .name, .unit, .amount, .gone, .fits, .long, .locked]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        let shelves = try await journal.foodShelves()
        guard let planID = i.planId else {
            let line = ShoppingRules.hasLine(try await ShoppingRules.extrasDoc(shelves).doc, i.line)
            return line?["ticked"] == nil ? [.gone] : []
        }
        guard let plan = try await shelves.doc(.mealPlans, id: planID), let ticks = ShoppingRules.ticks(of: plan),
            ticks["lines"]?.object?[i.line] != nil
        else { return [.gone] }
        return []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        let shelves = try await journal.foodShelves()
        guard let planID = i.planId else {
            let (doc, docID) = try await ShoppingRules.extrasDoc(shelves)
            guard let doc else { throw ShelfError.conflict }
            let body = ShoppingRules.editLine(doc.body, id: i.line) { l in
                l["ticked"] = nil
                return true
            }
            try await shelves.apply([.put(.shopping, id: docID, body: body, basedOn: doc.rev, createdAtMs: 0)], action: id.rawValue)
            return Change(writes: [], refs: [], undo: nil)
        }
        guard let plan = try await shelves.doc(.mealPlans, id: planID), var ticks = ShoppingRules.ticks(of: plan),
            let had = ticks["lines"]?.object?[i.line]?.object, let itemID = had["item"]?.string
        else { throw ShelfError.conflict }
        ShoppingRules.setLine(&ticks, i.line, nil)
        let doc = try await shelves.doc(.kitchenItems, id: itemID)
        let item = doc.flatMap { KitchenItem.read($0.body) }
        let added = had["added"]?.number
        let unit = had["unit"]?.string
        if shelves.home.shared {
            // An item the tick made may exist only as a change still waiting, as master's kitchenWithPending reads it.
            let waiting = ticks["pending"]?.array?.compactMap(\.object).last { $0["item"]?.string == itemID && $0["take"] == .bool(false) }
            let named = item.map { ($0.name, $0.place.rawValue) }
                ?? waiting.flatMap { w in w["name"]?.string.flatMap { n in w["place"]?.string.map { (n, $0) } } }
            if let (itemName, place) = named {
                var change = JSONObject([
                    "id": .string(ShoppingRules.pendingID()), "item": .string(itemID), "take": .bool(true),
                    "name": .string(itemName), "place": .string(place),
                ])
                if let added, let unit {
                    change["added"] = .double(added)
                    change["unit"] = .string(unit)
                }
                ShoppingRules.addPending(&ticks, change)
                guard ShoppingRules.fits(ticks) else { throw TicksFull() }
            }
        } else if let doc, let item, item.unit?.rawValue == unit {
            let rest = (item.amount ?? 0) - (added ?? .infinity)
            if added == nil || rest <= 1e-9 {
                try await shelves.apply([.delete(.kitchenItems, id: itemID, basedOn: doc.rev)], action: id.rawValue)
            } else {
                try await shelves.apply(
                    [.put(.kitchenItems, id: itemID, body: ShoppingRules.stamped(doc.body, amount: rest, now: ctx.now), basedOn: doc.rev, createdAtMs: doc.createdAtMs ?? 0)],
                    action: id.rawValue)
            }
        }
        try await shelves.putTicks(planID: planID, ticks, action: id.rawValue)
        return Change(writes: [], refs: [], undo: nil)
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        if let name = i.name { return "Unticked \(name)." }
        let doc = try? await ShoppingRules.extrasDoc(try await journal.foodShelves()).doc
        return "Unticked \(ShoppingRules.hasLine(doc, i.line)?["name"]?.string ?? "the line")."
    }

    public static func words(_ code: RefusalCode) -> String? { ShoppingRules.words(code) }
}

/// `shopping.setShop {shop?}`: the supermarket each line's search opens, kept on the training profile where the frozen
/// app reads it, so there is one to choose only once there is a profile.
public enum ShoppingSetShop: Action {
    public struct Input: Codable, Sendable, Equatable {
        /// A `Supermarket`; nil: none.
        public var shop: String?
        public init(shop: Supermarket?) { self.shop = shop?.rawValue }
    }

    public static let id = ActionID("shopping.setShop")
    public static let policy = ApplyPolicy.uiOnly
    public static let entryPoints: [EntryPoint] = [.route("food.shopping"), .route("food.settings")]
    public static let schema = Schema.object(
        properties: [("shop", .string(values: Supermarket.allCases.map(\.rawValue)))], required: [])
    public static let codes: [RefusalCode] = [.shape, .gone, .locked]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        guard let record = try await journal.record(.trainingProfiles, id: ctx.person) else { return [.gone] }
        return record.opened.flatMap { TrainingProfile.read($0, zone: ctx.timeZone) } == nil ? [.locked] : []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        guard let old = try await journal.record(.trainingProfiles, id: ctx.person), var o = old.opened else { throw UndoGone() }
        o["supermarket"] = i.shop.map(JSONValue.string)
        return Change(
            writes: [try Writes.updateRecord(.trainingProfiles, id: old.id, content: o, sealer: sealer)],
            refs: [RecordRef(.trainingProfiles, old.id)], undo: nil)
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        i.shop.flatMap(Supermarket.init(rawValue:)).map { "Lines search \($0.label)." } ?? "No supermarket."
    }

    public static func words(_ code: RefusalCode) -> String? {
        code == .gone ? "Set up Training first: your supermarket is kept with it." : ShoppingRules.words(code)
    }
}

/// `spend.log {total, at, from}`: a shop's total in the person's own `foodSpend`, typed or read from a receipt on the
/// phone. With `id` it changes that shop: its total, time and how it was entered, every other key kept.
public enum SpendLog: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var id: String?
        public var total: Double
        /// Nil: now, or a changed shop's own time.
        public var at: Date?
        /// `typed` or `receipt`; nil: `typed`, or how a changed shop was entered.
        public var from: String?
        public init(id: String? = nil, total: Double, at: Date? = nil, from: String? = nil) {
            self.id = id
            self.total = total
            self.at = at
            self.from = from
        }
    }

    public static let id = ActionID("spend.log")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("log.shop"), .coach]
    public static let schema = Schema.object(
        properties: [
            ("id", .string(minUTF16: 1, maxUTF16: 128)),
            ("total", .number(exclusiveMinimum: 0, maximum: FoodSpend.maxTotal, refusal: .amount)),
            ("at", .string(format: "date-time")), ("from", .string(values: ["typed", "receipt"])),
        ], required: ["total"])
    public static let codes: [RefusalCode] = [.shape, .amount, .future, .gone, .long, .locked]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        if FoodSpend.boundedTotal(.double(i.total)) == nil { return [.amount] }
        if let at = i.at, at > ctx.now.addingTimeInterval(60) { return [.future] }
        if let id = i.id, try await journal.foodShelves().doc(.foodSpend, id: id) == nil { return [.gone] }
        return []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        let shelves = try await journal.foodShelves()
        let total = FoodSpend.boundedTotal(.double(i.total))!
        let had = try await i.id.asyncMap { try await shelves.doc(.foodSpend, id: $0) } ?? nil
        var body = had?.body ?? JSONObject(["v": .int(1)])
        if i.at != nil || had == nil { body["at"] = .int(ShoppingRules.ms(i.at ?? ctx.now)) }
        body["total"] = .double(total)
        if body["currency"]?.string == nil { body["currency"] = .string(ctx.locale.currency?.identifier ?? "GBP") }
        if i.from != nil || had == nil { body["via"] = .string(i.from ?? "typed") }
        let shop = had?.id ?? ctx.newID(), made = had?.createdAtMs ?? ShoppingRules.ms(ctx.now)
        try await shelves.apply([.put(.foodSpend, id: shop, body: body, basedOn: had?.rev, createdAtMs: made)], action: id.rawValue)
        return Change(
            writes: [], refs: [],
            undo: [.restoreShelves(ShelfUndo(rows: [.restore(.foodSpend, id: shop, was: had?.body, createdAtMs: made, left: body)]))])
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        let total = (FoodSpend.boundedTotal(.double(i.total)) ?? i.total)
            .formatted(.currency(code: ctx.locale.currency?.identifier ?? "GBP").locale(ctx.locale))
        return i.id == nil ? "Shop logged: \(total)." : "Shop changed: \(total)."
    }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .shape: "That isn't a shop Penchant can save."
        case .amount: "A shop's total is from 0.01 to 10,000."
        case .future: "That shop is in the future."
        case .gone: "That shop is no longer there."
        case .long: "That shop is too long to save."
        case .locked: "Your shops can't be opened on this phone yet."
        default: nil
        }
    }
}

/// `spend.delete {id}`: a shop taken out of the week's total.
public enum SpendDelete: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var id: String
        public init(id: String) { self.id = id }
    }

    public static let id = ActionID("spend.delete")
    public static let policy = ApplyPolicy.confirm(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("log.shop"), .coach]
    public static let schema = Schema.object(properties: [("id", .string(minUTF16: 1, maxUTF16: 128))], required: ["id"])
    public static let codes: [RefusalCode] = [.shape, .gone, .long, .locked, .amount]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        try await journal.foodShelves().doc(.foodSpend, id: i.id) == nil ? [.gone] : []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        let shelves = try await journal.foodShelves()
        guard let had = try await shelves.doc(.foodSpend, id: i.id) else { throw UndoGone() }
        try await shelves.apply([.delete(.foodSpend, id: i.id, basedOn: had.rev)], action: id.rawValue)
        let back = ShelfUndo.Row.restore(.foodSpend, id: i.id, was: had.body, createdAtMs: had.createdAtMs ?? ShoppingRules.ms(ctx.now), left: nil)
        return Change(writes: [], refs: [], undo: [.restoreShelves(ShelfUndo(rows: [back]))])
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        let had = try await journal.foodShelves().doc(.foodSpend, id: i.id).flatMap { FoodSpend.read(.object($0.body)) }
        return had.map { "Shop deleted: \($0.total.formatted(.currency(code: $0.currency).locale(ctx.locale)))." } ?? "Shop deleted."
    }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .shape: "That shop couldn't be found."
        case .gone: "That shop is no longer there."
        case .long: "That shop is too long to save."
        case .locked: "Your shops can't be opened on this phone yet."
        case .amount: "That shop's total is out of range."
        default: nil
        }
    }
}

extension Optional {
    fileprivate func asyncMap<T>(_ f: (Wrapped) async throws -> T) async rethrows -> T? {
        guard let self else { return nil }
        return try await f(self)
    }
}
