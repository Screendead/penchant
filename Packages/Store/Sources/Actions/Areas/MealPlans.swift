import Foundation
import Store

extension ActionArea {
    /// `mealPlan.editMeal`, `mealPlan.had`, `mealPlan.setCook`: a plan is changed in the frozen app's shape, key by
    /// key; Undo puts the week back as it was.
    static var mealPlans: ActionArea {
        ActionArea(
            actions: [MealPlanEditMeal.self, MealPlanHad.self, MealPlanSetCook.self],
            what: [
                (MealPlanEditMeal.id, "A meal in the plan"), (MealPlanHad.id, "A planned meal eaten"),
                (MealPlanSetCook.id, "Who cooks a planned meal"),
            ])
    }
}

// MARK: The rules every plan action shares

/// Plans are the frozen app's `mealPlans` documents. A change edits the stored body in place, so keys this build
/// does not know survive, and the result must still read as a plan before it is written.
public enum MealPlanRules {
    /// A plan made by hand needs the frozen shape's `kcal`; a day chosen by hand is never held to it.
    public static let handKcal: Int64 = 2000
    static let planIDSchema = Schema.string(minUTF16: 1, maxUTF16: 128)
    static let mealIDSchema = Schema.string(minUTF16: 1, maxUTF16: 64)

    struct Found {
        let doc: ShelfDoc
        let plan: MealPlan
        let day: Int
        let meal: Int
        var stored: PlannedMeal { plan.days[day].meals[meal] }
    }

    static func find(_ planID: String, _ mealID: String, in shelves: any FoodShelves) async throws -> Found? {
        guard let doc = try await shelves.doc(.mealPlans, id: planID), let plan = MealPlan.read(.object(doc.body)) else {
            return nil
        }
        for (d, day) in plan.days.enumerated() {
            for (m, meal) in day.meals.enumerated()
            where PlannedMealRef(week: plan.weekStart, day: day.day, slot: meal.slot, name: meal.name).id == mealID {
                return Found(doc: doc, plan: plan, day: d, meal: m)
            }
        }
        return nil
    }

    /// `body` with `days[day].meals[meal]` changed by `change`, every other key as stored.
    static func editing(_ body: JSONObject, day: Int, meal: Int, _ change: (inout JSONObject) -> Void) -> JSONObject? {
        var out = body
        guard var days = out["days"]?.array, day < days.count, var d = days[day].object, var meals = d["meals"]?.array,
            meal < meals.count, var m = meals[meal].object
        else { return nil }
        change(&m)
        meals[meal] = .object(m)
        d["meals"] = .array(meals)
        days[day] = .object(d)
        out["days"] = .array(days)
        return out
    }

    /// The servings of `meal` that `uid` eats: their portion in a household plan, else one; nil when only the
    /// children eat it (`servingsFor` on master).
    static func servings(_ meal: PlannedMeal, _ uid: String) -> Double? {
        if meal.childOnly { return nil }
        if meal.portions.isEmpty { return 1 }
        let n = meal.portions.first { $0.uid == uid }?.servings ?? 0
        return n > 0 ? n : nil
    }

    /// The cooked meal `meal` is, or is eaten from.
    static func cookedOf(_ plan: MealPlan, _ meal: PlannedMeal) -> PlannedMeal? {
        guard let from = meal.leftover else { return meal }
        return plan.days.first { $0.day == from }?.meals.first { $0.leftover == nil && sameName($0.name) == sameName(meal.name) }
    }

    static func put(_ doc: ShelfDoc, body: JSONObject, nowMs: Int64) -> ShelfChange {
        .put(.mealPlans, id: doc.id, body: body, basedOn: doc.rev, createdAtMs: doc.createdAtMs ?? nowMs)
    }

    static func restore(_ doc: ShelfDoc?, id: String, left: JSONObject?, nowMs: Int64) -> ShelfUndo.Row {
        .restore(.mealPlans, id: id, was: doc?.body, createdAtMs: doc?.createdAtMs ?? nowMs, left: left)
    }

    /// One plan change, read again and applied once more on a conflict.
    static func commit(
        _ action: ActionID, in journal: Journal,
        _ make: (any FoodShelves) async throws -> (changes: [ShelfChange], undo: [ShelfUndo.Row])
    ) async throws -> Change {
        let shelves = try await journal.foodShelves()
        for attempt in 0..<2 {
            let (changes, rows) = try await make(shelves)
            do {
                try await KitchenRules.apply(changes, to: shelves, action: action.rawValue)
                return Change(writes: [], refs: [], undo: [.restoreShelves(ShelfUndo(rows: rows))])
            } catch ShelfError.conflict where attempt == 0 {
                continue
            }
        }
        throw PlanRefusal(code: .changed)
    }

    static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .shape: "That can't be saved in the plan as it is."
        case .gone: "That meal isn't in the plan any more."
        case .planCheck: "That can't go in the plan."
        case .notReached: "The shared plan needs a connection to change. Nothing was changed."
        case .changed: "The plan changed on the other phone at the same moment. Try it again."
        case .locked: "The plan can't be opened on this phone yet."
        case .notHousehold: "Only a household plan has a cook."
        case .long: "That's too long to save in the plan."
        case .amount: "That amount can't be saved in the plan."
        default: nil
        }
    }

    static let codes: [RefusalCode] = [.shape, .gone, .locked, .notReached, .changed]
}

// MARK: mealPlan.editMeal

/// `mealPlan.editMeal`: one slot of one day set to a dish by hand, the plan made if the week has none. The slot's
/// time, cook, portions and children stay; the dish brings its own recipe, since the frozen app refuses a cooked
/// meal without servings, figures, minutes, 1 to 15 ingredients and 3 to 6 steps.
public enum MealPlanEditMeal: Action {
    public struct Dish: Codable, Sendable, Equatable {
        public var name: String
        public var servings: Int64
        /// One serving's kcal, proteinG, carbG, fatG and fibreG.
        public var per: [String: Double]
        public var minutes: Int64
        public var ingredients: [Ingredient]
        public var steps: [String]

        public struct Ingredient: Codable, Sendable, Equatable {
            public var name: String
            public var amount: Double
            public var unit: String
            public init(name: String, amount: Double, unit: String) {
                self.name = name
                self.amount = amount
                self.unit = unit
            }
        }

        public init(name: String, servings: Int64, per: [String: Double], minutes: Int64, ingredients: [Ingredient], steps: [String]) {
            self.name = name
            self.servings = servings
            self.per = per
            self.minutes = minutes
            self.ingredients = ingredients
            self.steps = steps
        }

        /// A planned meal's own recipe.
        public init(_ m: PlannedMeal) {
            let f = m.per
            self.init(
                name: m.name, servings: m.servings ?? 1,
                per: ["kcal": f?.kcal ?? 0, "proteinG": f?.proteinG ?? 0, "carbG": f?.carbG ?? 0, "fatG": f?.fatG ?? 0, "fibreG": f?.fibreG ?? 0],
                minutes: m.minutes ?? 0,
                ingredients: m.ingredients.map { Ingredient(name: $0.name, amount: $0.amount, unit: $0.unit.rawValue) },
                steps: m.steps)
        }
    }

    public struct Input: Codable, Sendable, Equatable {
        public var day: String
        public var slot: String
        /// The meal it replaces; nil adds one to the slot.
        public var mealID: String?
        public var dish: Dish
        public init(day: String, slot: String, mealID: String? = nil, dish: Dish) {
            self.day = day
            self.slot = slot
            self.mealID = mealID
            self.dish = dish
        }
    }

    public static let id = ActionID("mealPlan.editMeal")
    public static let policy = ApplyPolicy.confirm(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("food.week"), .coach]
    static let figures = ["kcal", "proteinG", "carbG", "fatG", "fibreG"]
    public static let schema = Schema.object(
        properties: [
            ("day", Schema.string(pattern: Schema.dayPattern, refusal: .day)),
            ("slot", Schema.string(values: ["breakfast", "lunch", "dinner", "snack"])),
            ("mealID", MealPlanRules.mealIDSchema),
            (
                "dish",
                .object(
                    properties: [
                        ("name", .string(minUTF16: 1, maxUTF16: 60, refusal: .name)),
                        ("servings", .integer(minimum: 1, maximum: 24)),
                        ("per", .object(properties: figures.map { ($0, Schema.number(maximum: 2500)) }, required: figures)),
                        ("minutes", .integer(minimum: 0, maximum: 240)),
                        (
                            "ingredients",
                            .array(
                                items: .object(
                                    properties: [
                                        ("name", .string(minUTF16: 1, maxUTF16: 60)),
                                        ("amount", .number(exclusiveMinimum: 0, maximum: 5000)),
                                        ("unit", .string(values: ["g", "ml", "item", "tsp", "tbsp"])),
                                    ], required: ["name", "amount", "unit"]), maxItems: 15)
                        ),
                        ("steps", .array(items: .string(minUTF16: 1, maxUTF16: 200), maxItems: 6)),
                    ], required: ["name", "servings", "per", "minutes", "ingredients", "steps"])
            ),
        ], required: ["day", "slot", "dish"])
    public static let codes: [RefusalCode] = MealPlanRules.codes + [.day, .name, .planCheck]

    static func mealJSON(_ dish: Dish, slot: String, over old: JSONObject?) -> JSONObject {
        var o = JSONObject(["slot": .string(slot)])
        if let time = old?["time"] { o["time"] = time }
        o["name"] = .string(dish.name.split(whereSeparator: \.isWhitespace).joined(separator: " "))
        o["servings"] = .int(dish.servings)
        o["per"] = .object(JSONObject(entries: figures.map { ($0, MealRules.number(dish.per[$0] ?? 0)) }))
        o["minutes"] = .int(dish.minutes)
        o["ingredients"] = .array(
            dish.ingredients.map {
                .object(JSONObject(["name": .string($0.name), "amount": MealRules.number($0.amount), "unit": .string($0.unit)]))
            })
        o["steps"] = .array(dish.steps.map(JSONValue.string))
        // The slot's own keys stay, and any key this build does not know; the cooked mark belongs to the dish replaced.
        for (k, v) in old ?? JSONObject() where o[k] == nil && !["made", "leftover"].contains(k) { o[k] = v }
        return o
    }

    static func monday(of day: DayKey) -> DayKey {
        let n = DayKey(year: 2024, month: 1, day: 1)!.days(to: day)  // a Monday
        return day.adding(days: -(((n % 7) + 7) % 7))
    }

    /// The plan after the edit, with the document it replaces (nil: a new plan, under `id`).
    static func plan(_ i: Input, shelves: any FoodShelves, ctx: ActionContext, newID: () -> String) async throws
        -> (id: String, was: ShelfDoc?, body: JSONObject, plan: MealPlan)
    {
        guard let day = DayKey(parsing: i.day) else { throw PlanRefusal(code: .day) }
        let week = monday(of: day).text
        let plans = try await shelves.read(.mealPlans).compactMap { d in MealPlan.read(.object(d.body)).map { (doc: d, plan: $0) } }
        let held = plans.filter { $0.plan.weekStart == week }.max { $0.plan.atMs < $1.plan.atMs }
        let members: [String] = if case .household(_, let m) = shelves.home { m } else { [] }
        var body: JSONObject
        let id: String
        if let held {
            body = held.doc.body
            id = held.doc.id
        } else {
            body = JSONObject([
                "v": .int(1), "weekStart": .string(week), "kcal": .int(MealPlanRules.handKcal), "days": .array([]),
                "at": .int(PlanRules.ms(ctx.now)),
            ])
            id = shelves.home.shared ? week : newID()
        }
        var days = body["days"]?.array ?? []
        if !days.contains(where: { $0.object?["day"]?.string == i.day }) {
            days.append(.object(JSONObject(["day": .string(i.day), "meals": .array([])])))
            days.sort { ($0.object?["day"]?.string ?? "") < ($1.object?["day"]?.string ?? "") }
        }
        guard let at = days.firstIndex(where: { $0.object?["day"]?.string == i.day }), var d = days[at].object else {
            throw PlanRefusal(code: .shape)
        }
        var meals = d["meals"]?.array ?? []
        var old: JSONObject?
        var index: Int?
        if let mealID = i.mealID {
            guard
                let n = meals.firstIndex(where: { m in
                    guard let o = m.object, let slot = o["slot"]?.string.flatMap(MealSlot.init(rawValue:)), let name = o["name"]?.string
                    else { return false }
                    return PlannedMealRef(week: week, day: i.day, slot: slot, name: name).id == mealID
                })
            else { throw PlanRefusal(code: .gone) }
            old = meals[n].object
            index = n
        }
        var meal = mealJSON(i.dish, slot: i.slot, over: old)
        if old == nil, members.count == 2 {
            meal["portions"] = .object(JSONObject(entries: members.map { ($0, .int(1)) }))
        }
        if let index { meals[index] = .object(meal) } else { meals.append(.object(meal)) }
        d["meals"] = .array(meals)
        days[at] = .object(d)
        body["days"] = .array(days)
        guard let plan = MealPlan.read(.object(body)) else { throw PlanRefusal(code: .shape) }
        return (id, held?.doc, body, plan)
    }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        do {
            let p = try await plan(i, shelves: try await journal.foodShelves(), ctx: ctx, newID: { "new" })
            guard let check = ctx.mealPlanCheck, check(p.plan, p.was?.id, i.day) == nil else { return [.planCheck] }
            return []
        } catch let r as PlanRefusal {
            return [r.code]
        }
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        let nowMs = PlanRules.ms(ctx.now)
        let ids = MintedIDs(ctx.newID)
        return try await MealPlanRules.commit(id, in: journal) { shelves in
            ids.rewind()
            let p = try await plan(i, shelves: shelves, ctx: ctx, newID: ids.next)
            guard let check = ctx.mealPlanCheck, check(p.plan, p.was?.id, i.day) == nil else { throw PlanRefusal(code: .planCheck) }
            let change = ShelfChange.put(
                .mealPlans, id: p.id, body: p.body, basedOn: p.was?.rev, createdAtMs: p.was?.createdAtMs ?? nowMs)
            return ([change], [MealPlanRules.restore(p.was, id: p.id, left: p.body, nowMs: nowMs)])
        }
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        let name = i.dish.name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard let day = DayKey(parsing: i.day) else { return "\(name) is in the plan." }
        return "\(name) for \(Wording.day(day, ctx: ctx))."
    }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .day: "That isn't a real date."
        case .name: "A dish needs a name of up to 60 letters."
        default: MealPlanRules.words(code)
        }
    }
}

// MARK: mealPlan.had

/// `mealPlan.had` ("I had this"): the meal logged at its plan's figures for the person's servings, its recipe
/// taken out of the kitchen and the meal marked cooked, once, however many people log it. Alone, every write is a
/// plain one that queues offline. In a household the mark and the takes are one transaction on the plan and at
/// most 15 items; offline the meal is still logged and the kitchen is left.
public enum MealPlanHad: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var planID: String
        public var mealID: String
        public init(planID: String, mealID: String) {
            self.planID = planID
            self.mealID = mealID
        }
    }

    public static let id = ActionID("mealPlan.had")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("food.week"), .need("tonight"), .coach]
    public static let schema = Schema.object(
        properties: [("planID", MealPlanRules.planIDSchema), ("mealID", MealPlanRules.mealIDSchema)], required: ["planID", "mealID"])
    public static let codes: [RefusalCode] = MealPlanRules.codes + [.future, .long, .unit, .amount]

    /// What is logged: the meal as one item, the person's servings of it at its plan's figures, a leftover's from
    /// its source (`plannedEntry` on master). Nil when they eat none of it or the plan holds no figures.
    static func logInput(_ f: MealPlanRules.Found, ctx: ActionContext) -> MealLog.Input? {
        let meal = f.stored
        guard let servings = MealPlanRules.servings(meal, ctx.person), let per = MealPlanRules.cookedOf(f.plan, meal)?.per else {
            return nil
        }
        func r(_ v: Double) -> Double { (v * servings * 10).rounded() / 10 }
        let item = MealItemInput(
            name: meal.name, amount: servings, unit: "serving", est: true,
            nutrients: ["kcal": r(per.kcal), "proteinG": r(per.proteinG), "carbG": r(per.carbG), "fatG": r(per.fatG), "fibreG": r(per.fibreG)])
        return MealLog.Input(day: ctx.today.text, text: meal.name, items: [item])
    }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        guard let f = try await MealPlanRules.find(i.planID, i.mealID, in: journal.foodShelves()) else { return [.gone] }
        guard let log = logInput(f, ctx: ctx) else { return [] }
        return try await MealLog.check(log, in: journal, ctx: ctx)
    }

    /// The meal marked and what its recipe takes from the kitchen, as changes and their Undo; nil when the meal is
    /// a leftover, marked already, or the kitchen's takes are not known here (a mark over nothing taken would stop
    /// anyone taking it later).
    static func cook(_ f: MealPlanRules.Found, shelves: any FoodShelves, ctx: ActionContext) async throws
        -> (changes: [ShelfChange], undo: [ShelfUndo.Row])?
    {
        guard f.stored.leftover == nil, f.stored.made == nil, let takes = ctx.recipeTakes else { return nil }
        let nowMs = PlanRules.ms(ctx.now)
        guard
            let body = MealPlanRules.editing(
                f.doc.body, day: f.day, meal: f.meal,
                { m in m["made"] = .object(JSONObject(["at": .int(nowMs), "by": .string(ctx.person)])) }),
            MealPlan.read(.object(body)) != nil
        else { throw PlanRefusal(code: .shape) }
        var changes = [MealPlanRules.put(f.doc, body: body, nowMs: nowMs)]
        var rows = [MealPlanRules.restore(f.doc, id: f.doc.id, left: body, nowMs: nowMs)]
        let held = try await KitchenRules.held(shelves)
        let kitchen = held.map { (id: $0.id, item: $0.item, createdAtMs: $0.createdAtMs) }
        let maxItems = shelves.home.shared ? MemoryFoodShelves.transactionDocs - 1 : nil
        for use in takes(f.stored, kitchen, maxItems) {
            guard let h = held.first(where: { $0.id == use.id }) else { continue }
            if let left = KitchenRules.takeFrom(h.item, take: use.amount, atMs: nowMs, via: .person) {
                changes.append(
                    .put(.kitchenItems, id: h.id, body: KitchenRules.body(left, over: h.doc.body), basedOn: h.doc.rev, createdAtMs: h.createdAtMs))
            } else {
                changes.append(.delete(.kitchenItems, id: h.id, basedOn: h.doc.rev))
            }
            rows.append(.putBack(id: h.id, before: h.doc.body, createdAtMs: h.createdAtMs, amount: use.amount))
        }
        return (changes, rows)
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        let shelves = try await journal.foodShelves()
        var shelfUndo: [UndoStep] = []
        for attempt in 0..<2 {
            guard let f = try await MealPlanRules.find(i.planID, i.mealID, in: shelves) else { throw PlanRefusal(code: .gone) }
            guard let cooked = try await cook(f, shelves: shelves, ctx: ctx) else { break }
            do {
                try await shelves.apply(cooked.changes, action: id.rawValue)
                shelfUndo = [.restoreShelves(ShelfUndo(rows: cooked.undo))]
                break
            } catch ShelfError.conflict where attempt == 0 {
                continue
            } catch ShelfError.notReached, ShelfError.locked {
                break
            }
        }
        guard let f = try await MealPlanRules.find(i.planID, i.mealID, in: shelves), let log = logInput(f, ctx: ctx) else {
            return Change(writes: [], refs: [], undo: shelfUndo)
        }
        let logged = try await MealLog.apply(log, in: journal, ctx: ctx, sealer: sealer)
        return Change(writes: logged.writes, refs: logged.refs, undo: (logged.undo ?? []) + shelfUndo)
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        guard let f = try await MealPlanRules.find(i.planID, i.mealID, in: journal.foodShelves()) else { return "Had it." }
        return "Had \(f.stored.name)."
    }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .future: "That meal's day hasn't come yet."
        case .long: "That meal is too long to save."
        case .unit, .amount: "That meal's figures can't be logged."
        default: MealPlanRules.words(code)
        }
    }
}

// MARK: mealPlan.setCook

/// `mealPlan.setCook`: who cooks a household's planned meal, one member or both, in the meal's own `cook` field so
/// the frozen app's Tonight shows it.
public enum MealPlanSetCook: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var planID: String
        public var mealID: String
        /// One or two member uids.
        public var cooks: [String]
        public init(planID: String, mealID: String, cooks: [String]) {
            self.planID = planID
            self.mealID = mealID
            self.cooks = cooks
        }
    }

    public static let id = ActionID("mealPlan.setCook")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.need("tonight"), .route("food.week"), .coach]
    public static let schema = Schema.object(
        properties: [
            ("planID", MealPlanRules.planIDSchema), ("mealID", MealPlanRules.mealIDSchema),
            ("cooks", .array(items: .string(minUTF16: 1, maxUTF16: 128), maxItems: 2)),
        ], required: ["planID", "mealID", "cooks"])
    public static let codes: [RefusalCode] = MealPlanRules.codes + [.notHousehold]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        let shelves = try await journal.foodShelves()
        guard case .household(_, let members) = shelves.home else { return [.notHousehold] }
        if i.cooks.isEmpty || !i.cooks.allSatisfy(members.contains) { return [.shape] }
        guard let f = try await MealPlanRules.find(i.planID, i.mealID, in: shelves) else { return [.gone] }
        return f.stored.leftover == nil ? [] : [.shape]
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        let nowMs = PlanRules.ms(ctx.now)
        let cooks = Array(Set(i.cooks)).sorted { $0.utf16.lexicographicallyPrecedes($1.utf16) }
        return try await MealPlanRules.commit(id, in: journal) { shelves in
            guard let f = try await MealPlanRules.find(i.planID, i.mealID, in: shelves) else { throw PlanRefusal(code: .gone) }
            guard
                let body = MealPlanRules.editing(
                    f.doc.body, day: f.day, meal: f.meal, { m in m["cook"] = .array(cooks.map(JSONValue.string)) }),
                MealPlan.read(.object(body)) != nil
            else { throw PlanRefusal(code: .shape) }
            return ([MealPlanRules.put(f.doc, body: body, nowMs: nowMs)], [MealPlanRules.restore(f.doc, id: f.doc.id, left: body, nowMs: nowMs)])
        }
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        if i.cooks.count > 1 { return "You're both cooking." }
        return i.cooks.first == ctx.person ? "You're cooking." : "Your partner is cooking."
    }

    public static func words(_ code: RefusalCode) -> String? { MealPlanRules.words(code) }
}
