import Foundation
import Store

extension ActionArea {
    /// `food.save`, `food.edit`, `food.delete`: saved foods inside `coachState`, through `Journal.applyCoachState`.
    static var foods: ActionArea {
        ActionArea(
            actions: [FoodSave.self, FoodEdit.self, FoodDelete.self],
            what: [
                (FoodSave.id, "A saved food"), (FoodEdit.id, "A change to a saved food"),
                (FoodDelete.id, "Deleting a saved food"),
            ])
    }
}

/// A food's figures as given: `nutrients` are for `basis` of `unit` (a serving of 30 g is basis 30), and a nutrient
/// left out is not known, never 0. Stored per 100 of `unit`, as the frozen app stores them.
public struct FoodFigures: Codable, Sendable, Equatable {
    /// `g` or `ml`.
    public var unit: String
    public var basis: Double
    /// By `Nutrient` raw value.
    public var nutrients: [String: Double]

    public init(unit: String, basis: Double, nutrients: [String: Double]) {
        self.unit = unit
        self.basis = basis
        self.nutrients = nutrients
    }

    /// The frozen app's `nutrients.scaled(100 / basis)`.
    var per100: [String: Double] {
        let by = 100 / basis
        return nutrients.mapValues { Nutrients.figure($0 * by) }
    }
}

/// The frozen app's rules for the foods list (lib/train/food/food.dart) and the one write path.
enum FoodRules {
    /// food.dart `maxFoods` and `maxFoodsBytes`: past either the least recently used go.
    static let maxFoods = 200
    static let maxBytes = 80 * 1024

    static let name = Schema.string(minUTF16: 1, maxUTF16: 60)
    static let brand = Schema.string(minUTF16: 1, maxUTF16: 40)
    static let amount = Schema.number(exclusiveMinimum: 0, maximum: 5000, refusal: .amount)
    static let unit = Schema.string(values: ["g", "ml"], refusal: .unit)
    static let source = Schema.string(values: ["label", "estimate"])

    static func most(_ n: Nutrient) -> Double {
        if n == .kcal { return 8000 }
        if n.rawValue.hasSuffix("Mg") { return 100_000 }
        if n.rawValue.hasSuffix("Ug") { return 1_000_000 }
        return 5000
    }

    static let nutrients = Schema.object(
        properties: Nutrient.allCases.map { ($0.rawValue, Schema.number(maximum: most($0), refusal: .amount)) },
        required: [])

    static let figures = Schema.object(
        properties: [
            ("unit", unit), ("basis", .number(exclusiveMinimum: 0, maximum: 2000, refusal: .amount)),
            ("nutrients", nutrients),
        ], required: ["unit", "basis", "nutrients"])

    /// food.dart `_same`.
    static func same(_ a: String, _ b: String) -> Bool { key(a) == key(b) }
    static func key(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }

    static func named(_ name: String, in foods: [CoachState.Food]) -> CoachState.Food? {
        foods.first { same($0.name, name) }
    }

    /// nutrients.dart `checkNutrients(per100, weight: 100)`, as `checkAction` runs it for `save_food`: `amount` for
    /// a misread figure, `changed` for energy far from what the macros give.
    static func check(per100 n: [String: Double]) -> RefusalCode? {
        var v = [Nutrient: Double]()
        for k in Nutrient.allCases { if let x = n[k.rawValue] { v[k] = x } }
        func of(_ k: Nutrient) -> Double { v[k] ?? 0 }
        func grams(_ k: Nutrient) -> Bool { k != .kcal && !k.rawValue.hasSuffix("Mg") && !k.rawValue.hasSuffix("Ug") }
        if v.contains(where: { $0.value < 0 || !$0.value.isFinite || $0.value > most($0.key) }) { return .amount }
        if of(.kcal) > 900 { return .amount }
        if v.contains(where: { grams($0.key) && $0.value > 100 }) { return .amount }
        let all = of(.proteinG) + of(.carbG) + of(.fatG) + of(.fibreG) + of(.saltG) + of(.alcoholG)
        if all > 105 { return .amount }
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

    /// `numberOut`: a whole double written as an integer.
    static func number(_ v: Double) -> JSONValue {
        v == v.rounded() && abs(v) < 9.2e18 ? .int(Int64(v)) : .double(v)
    }

    /// A food in the frozen app's stored shape, read back through the frozen reader: nil when that reader would
    /// drop it.
    static func food(
        name: String, brand: String?, unit: String, per100: [String: Double], serving: Double?, pack: Double?,
        source: String, at: Date
    ) -> CoachState.Food? {
        var n = JSONObject()
        for k in Nutrient.allCases { if let v = per100[k.rawValue] { n[k.rawValue] = number(v) } }
        var o = JSONObject(["name": .string(name.trimmingCharacters(in: .whitespacesAndNewlines))])
        if let brand { o["brand"] = .string(brand.trimmingCharacters(in: .whitespacesAndNewlines)) }
        o["unit"] = .string(unit)
        o["per100"] = .object(n)
        if let serving { o["serving"] = number(serving) }
        if let pack { o["pack"] = number(pack) }
        o["source"] = .string(source)
        o["at"] = .int(RecordRules.ms(at))
        return CoachState.read(.object(JSONObject(["foods": .array([.object(o)])]))).foods.first
    }

    /// The bytes one food takes in the stored list.
    static func bytes(_ f: CoachState.Food) -> Int {
        var s = CoachState()
        s.foods = [f]
        return s.json["foods"]?.array?.first.map { JSON.encode($0).count } ?? 0
    }

    /// food.dart `withFood`: `food` saved last (the most recently used), in place of one of its name or of
    /// `replacing`, the least recently used dropped past the limits.
    static func with(_ food: CoachState.Food, in foods: [CoachState.Food], replacing: String? = nil)
        -> [CoachState.Food]
    {
        fitting(foods.filter { f in !same(f.name, food.name) && !(replacing.map { same(f.name, $0) } ?? false) } + [food])
    }

    /// food.dart `usedFood`: the first food called `name` moved to the end, the most recently used.
    static func used(_ name: String, in foods: [CoachState.Food]) -> [CoachState.Food] {
        guard let at = foods.firstIndex(where: { same($0.name, name) }) else { return foods }
        var out = foods
        out.append(out.remove(at: at))
        return out
    }

    static func fitting(_ foods: [CoachState.Food]) -> [CoachState.Food] {
        var room = maxBytes
        var from = foods.count
        while from > 0 && foods.count - from < maxFoods {
            room -= bytes(foods[from - 1]) + 1
            if room < 0 { break }
            from -= 1
        }
        return Array(foods[from...])
    }

    static func readOnly(_ copy: CoachStateCopy?) -> Bool { copy.map { !$0.state.writable } ?? false }

    /// Rewrites the stored state with `change` and writes it while the stored `rev` is still the one read. When
    /// another device wrote in between, the state is read again and `change` applied to it, once.
    static func commit(
        _ action: ActionID, in journal: Journal, ctx: ActionContext, sealer: Sealer, _ change: (inout CoachState) -> Void
    ) async throws {
        for attempt in 0..<2 {
            let copy = try await journal.coachState()
            let plaintext: Data
            do {
                plaintext = try CoachState.rewrite(copy?.plaintext ?? Data("{}".utf8), change)
            } catch let r as CoachState.Refusal {
                throw r == .readOnly ? WriteRefusal.locked : WriteRefusal.tooLarge
            }
            let write = try Writes.coachState(
                uid: ctx.person, plaintext: plaintext, rev: (copy?.rev ?? 0) + 1, createdAt: ctx.now, sealer: sealer)
            do {
                try await journal.applyCoachState(write, basedOn: copy?.rev, action: action.rawValue)
                return
            } catch CoachStateWriteError.stale where attempt == 0 {
                continue
            }
        }
    }

    /// Undo of a food action: the foods and the usuals as `s` holds them, taken inside `commit`'s change so it is
    /// the state the write was based on.
    static func restore(_ s: CoachState) -> UndoStep { .restoreFoods(s.foods, usuals: s.usuals) }

    /// What `restoreFoods` puts back, for telling whether it moved since: another write to the coach state that
    /// leaves the foods and usuals alone does not stop the undo.
    static func fingerprint(_ s: CoachState) -> String {
        var part = CoachState()
        part.foods = s.foods
        part.usuals = s.usuals
        return String(decoding: JSON.encode(.object(part.json)), as: UTF8.self)
    }

    static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .name: "Give the food a name."
        case .amount: "Those figures can't all be right for that amount. Check them against the label."
        case .changed: "The energy doesn't match the protein, carbs and fat. Check the figures."
        case .unit: "Give the figures per grams or millilitres."
        case .sameName: "You already have a food with that name. Pick another name."
        case .gone: "That food isn't saved any more."
        case .locked: "A newer version of Penchant wrote your foods. Update Penchant to change them."
        case .long: "Your saved foods are full. Delete one first."
        case .inUse: "That food is a habit's usual. Change the usual first."
        default: RecordRules.words(code, thing: "food")
        }
    }
}

/// `food.save` (alias `save_food`): a food by hand or from a label. A food of the same name is replaced, keeping
/// what it counts as, as the frozen app does when a label is read again.
public enum FoodSave: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var name: String
        public var brand: String?
        public var figures: FoodFigures
        /// One serving, in the figures' unit.
        public var serving: Double?
        public var pack: Double?
        /// `label` or `estimate`; nil: figures from a label or the person.
        public var source: String?

        public init(
            name: String, brand: String? = nil, figures: FoodFigures, serving: Double? = nil, pack: Double? = nil,
            source: String? = nil
        ) {
            self.name = name
            self.brand = brand
            self.figures = figures
            self.serving = serving
            self.pack = pack
            self.source = source
        }
    }

    public static let id = ActionID("food.save")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("foods"), .coach]
    public static let schema = Schema.object(
        properties: [
            ("name", FoodRules.name), ("brand", FoodRules.brand), ("figures", FoodRules.figures),
            ("serving", FoodRules.amount), ("pack", FoodRules.amount), ("source", FoodRules.source),
        ], required: ["name", "figures"])
    public static let codes: [RefusalCode] = [.shape, .name, .unit, .amount, .changed, .locked, .long]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        if FoodRules.key(i.name).isEmpty { return [.name] }
        if let code = FoodRules.check(per100: i.figures.per100) { return [code] }
        if FoodRules.readOnly(try await journal.coachState()) { return [.locked] }
        return made(i, ctx: ctx) == nil ? [.shape] : []
    }

    static func made(_ i: Input, ctx: ActionContext) -> CoachState.Food? { food(i, at: ctx.now) }

    /// The food `i` saves.
    public static func food(_ i: Input, at: Date) -> CoachState.Food? {
        guard i.figures.basis > 0 else { return nil }
        return FoodRules.food(
            name: i.name, brand: i.brand, unit: i.figures.unit, per100: i.figures.per100, serving: i.serving,
            pack: i.pack, source: i.source ?? "label", at: at)
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        guard let made = made(i, ctx: ctx) else { throw WriteRefusal.badShape }
        var before: UndoStep?
        try await FoodRules.commit(id, in: journal, ctx: ctx, sealer: sealer) { s in
            before = FoodRules.restore(s)
            var food = made
            food.counts = FoodRules.named(made.name, in: s.foods)?.counts
            let next = FoodRules.with(food, in: s.foods)
            // Full, the one had longest ago goes, not the one saved longest ago.
            let had = ctx.events?.had ?? { _ in nil }
            s.foods = next.count > s.foods.count || FoodRules.named(made.name, in: s.foods) != nil
                ? next : FoodRules.with(food, in: s.foods.enumerated().sorted { (had($0.element.name) ?? $0.element.atMs, $0.offset) < (had($1.element.name) ?? $1.element.atMs, $1.offset) }.map(\.element))
        }
        return Change(writes: [], refs: [RecordRef(.coachState, ctx.person)], undo: before.map { [$0] })
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        "Saved \(i.name.trimmingCharacters(in: .whitespacesAndNewlines))."
    }

    public static func words(_ code: RefusalCode) -> String? { FoodRules.words(code) }
}

/// What one of a saved food counts as on a habit.
public struct FoodCountInput: Codable, Sendable, Equatable {
    public var habitId: String
    public var quantity: Double

    public init(habitId: String, quantity: Double) {
        self.habitId = habitId
        self.quantity = quantity
    }

    static let schema = Schema.object(
        properties: [("habitId", HabitRules.idSchema), ("quantity", EntryRules.quantity)], required: ["habitId", "quantity"])
}

/// `food.edit`: a saved food's name, brand, figures, serving or pack, and what one of it counts as. Anything left out stays as stored, and no
/// meal changes: meals hold their own figures.
public enum FoodEdit: Action {
    public struct Input: Codable, Sendable, Equatable {
        /// The saved food's name.
        public var food: String
        public var name: String?
        public var brand: Patch<String> = .keep
        public var figures: FoodFigures?
        public var serving: Patch<Double> = .keep
        public var pack: Patch<Double> = .keep
        /// Empty: it counts as nothing.
        public var counts: [FoodCountInput]?
        /// `label` or `estimate`; nil: a label's where the figures change.
        public var source: String?

        public init(food: String) { self.food = food }

        enum CodingKeys: String, CodingKey { case food, name, brand, figures, serving, pack, counts, source }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            food = try c.decode(String.self, forKey: .food)
            name = try c.decodeIfPresent(String.self, forKey: .name)
            brand = try c.patch(.brand)
            figures = try c.decodeIfPresent(FoodFigures.self, forKey: .figures)
            serving = try c.patch(.serving)
            pack = try c.patch(.pack)
            counts = try c.decodeIfPresent([FoodCountInput].self, forKey: .counts)
            source = try c.decodeIfPresent(String.self, forKey: .source)
        }

        public func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(food, forKey: .food)
            try c.encodeIfPresent(counts, forKey: .counts)
            try c.encodeIfPresent(source, forKey: .source)
            try c.encodeIfPresent(name, forKey: .name)
            try c.patch(brand, .brand)
            try c.encodeIfPresent(figures, forKey: .figures)
            try c.patch(serving, .serving)
            try c.patch(pack, .pack)
        }
    }

    public static let id = ActionID("food.edit")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("foods"), .coach]
    public static let schema = Schema.object(
        properties: [
            ("food", FoodRules.name), ("name", FoodRules.name), ("brand", .nullable(FoodRules.brand)),
            ("figures", FoodRules.figures), ("serving", .nullable(FoodRules.amount)),
            ("pack", .nullable(FoodRules.amount)), ("counts", .array(items: FoodCountInput.schema, maxItems: 4)),
            ("source", FoodRules.source),
        ], required: ["food"])
    public static let codes: [RefusalCode] = [.shape, .name, .sameName, .unit, .amount, .changed, .gone, .locked, .long]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        if let name = i.name, FoodRules.key(name).isEmpty { return [.name] }
        if let f = i.figures, let code = FoodRules.check(per100: f.per100) { return [code] }
        let copy = try await journal.coachState()
        if FoodRules.readOnly(copy) { return [.locked] }
        let foods = copy?.state.foods ?? []
        guard let old = FoodRules.named(i.food, in: foods) else { return [.gone] }
        for c in i.counts ?? [] where try await journal.habit(id: c.habitId) == nil { return [.gone] }
        if let name = i.name, !FoodRules.same(name, old.name), FoodRules.named(name, in: foods) != nil {
            return [.sameName]
        }
        return edited(old, i, ctx: ctx) == nil ? [.shape] : []
    }

    /// `old` with the input applied, read back through the frozen reader. What the input leaves out is kept: what
    /// it counts as, its batch and its photo included.
    static func edited(_ old: CoachState.Food, _ i: Input, ctx: ActionContext) -> CoachState.Food? {
        let per100 =
            i.figures?.per100 ?? Dictionary(uniqueKeysWithValues: old.per100.values.map { ($0.key.rawValue, $0.value) })
        guard
            var food = FoodRules.food(
                name: i.name ?? old.name, brand: i.brand.applied(to: old.brand),
                unit: i.figures?.unit ?? old.unit.rawValue, per100: per100, serving: i.serving.applied(to: old.serving),
                pack: i.pack.applied(to: old.pack), source: i.source ?? (i.figures == nil ? old.source.rawValue : "label"),
                at: ctx.now)
        else { return nil }
        food.photo = old.photo
        // One is its serving, a drink's pack where it has none, else 100 g or ml.
        food.counts = i.counts.map { c in
            CoachState.FoodCounts(
                size: food.serving ?? (food.unit == .ml ? food.pack : nil) ?? 100,
                habits: c.map { CoachState.HabitAmount(habit: $0.habitId, amount: $0.quantity) })
        } ?? old.counts
        food.batch = old.batch
        return food
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        var missing = false
        var before: UndoStep?
        try await FoodRules.commit(id, in: journal, ctx: ctx, sealer: sealer) { s in
            before = FoodRules.restore(s)
            guard let old = FoodRules.named(i.food, in: s.foods), let food = edited(old, i, ctx: ctx) else {
                missing = true
                return
            }
            s.foods = FoodRules.with(food, in: s.foods, replacing: old.name)
            if !FoodRules.same(food.name, old.name) {
                for k in s.usuals.indices where FoodRules.same(s.usuals[k].usual.food, old.name) {
                    s.usuals[k].usual.food = food.name
                }
            }
        }
        if missing { throw UndoGone() }
        return Change(writes: [], refs: [RecordRef(.coachState, ctx.person)], undo: before.map { [$0] })
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        "Changed \((i.name ?? i.food).trimmingCharacters(in: .whitespacesAndNewlines))."
    }

    public static func words(_ code: RefusalCode) -> String? { FoodRules.words(code) }
}

/// `food.delete`: forgets a saved food. Meals that used it keep their own figures.
public enum FoodDelete: Action {
    public struct Input: Codable, Sendable, Equatable {
        /// The saved food's name.
        public var food: String
        public init(food: String) { self.food = food }
    }

    public static let id = ActionID("food.delete")
    public static let policy = ApplyPolicy.confirm(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("foods"), .coach]
    public static let schema = Schema.object(properties: [("food", FoodRules.name)], required: ["food"])
    public static let codes: [RefusalCode] = [.shape, .gone, .inUse, .locked]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        let copy = try await journal.coachState()
        if FoodRules.readOnly(copy) { return [.locked] }
        guard let state = copy?.state, FoodRules.named(i.food, in: state.foods) != nil else { return [.gone] }
        if state.usuals.contains(where: { FoodRules.same($0.usual.food, i.food) }) { return [.inUse] }
        return []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        var before: UndoStep?
        try await FoodRules.commit(id, in: journal, ctx: ctx, sealer: sealer) { s in
            before = FoodRules.restore(s)
            s.foods.removeAll { FoodRules.same($0.name, i.food) }
        }
        return Change(writes: [], refs: [RecordRef(.coachState, ctx.person)], undo: before.map { [$0] })
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        "Deleted \(i.food.trimmingCharacters(in: .whitespacesAndNewlines))."
    }

    public static func words(_ code: RefusalCode) -> String? { FoodRules.words(code) }
}
