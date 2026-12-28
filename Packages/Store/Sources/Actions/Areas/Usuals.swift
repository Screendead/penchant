import Foundation
import Store

extension ActionArea {
    /// `entry.food`, `entry.finish`, `food.countsAs`, `food.usual`: what an entry was, and what goes with a habit when nobody
    /// says (`docs/fitness/one-event.md` on `master`).
    static var usuals: ActionArea {
        ActionArea(
            actions: [EntryFood.self, TapFinish.self, FoodCountsAs.self, FoodUsual.self],
            what: [
                (EntryFood.id, "The food of an entry"), (TapFinish.id, "The usual food of an entry"),
                (FoodCountsAs.id, "What a food counts as"), (FoodUsual.id, "A habit's usual food"),
            ])
    }
}

private func foodWords(_ code: RefusalCode) -> String? {
    switch code {
    case .gone: "That entry is gone."
    case .amount: "That's more or less of it than an entry can hold."
    case .inUse: "That food isn't saved any more."
    default: FoodRules.words(code)
    }
}

/// `entry.food`: the food an entry was: another, or with none given no food.
public enum EntryFood: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var entryId: String
        /// A saved food's name.
        public var food: String?
        public var amount: Double?
        public var unit: String?

        public init(entryId: String, food: String? = nil, amount: Double? = nil, unit: AmountUnit? = nil) {
            self.entryId = entryId
            self.food = food
            self.amount = amount
            self.unit = unit?.rawValue
        }
    }

    public static let id = ActionID("entry.food")
    public static let policy = ApplyPolicy.page(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("entry")]
    public static let schema = Schema.object(
        properties: [
            ("entryId", HabitRules.idSchema), ("food", FoodRules.name), ("amount", FoodRules.amount),
            ("unit", .string(values: ["g", "ml", "serving", "pack"], refusal: .unit)),
        ], required: ["entryId"])
    public static let codes: [RefusalCode] = [.shape, .gone, .locked, .amount, .unit, .inUse, .long]

    private static func item(_ i: Input, _ ctx: ActionContext) -> (item: MealItem?, code: RefusalCode?) {
        guard let name = i.food else { return (nil, nil) }
        guard let food = ctx.events?.state.food(named: name) else { return (nil, .inUse) }
        guard let item = FoodCounting.eaten(food, i.amount ?? 1, i.unit.flatMap(AmountUnit.init(rawValue:)) ?? .serving) else { return (nil, .amount) }
        return (item, nil)
    }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        guard let e = try await journal.entry(id: i.entryId) else { return [.gone] }
        if e.locked { return [.locked] }
        return item(i, ctx).code.map { [$0] } ?? []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        var desk = try await EventDesk(journal, ctx: ctx, entries: [i.entryId])
        desk.setFood(i.entryId, item(i, ctx).item)
        return try desk.change(sealer)
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        let had = try await EventDesk(journal, ctx: ctx, entries: [i.entryId]).food(i.entryId)?.item
        guard let item = item(i, ctx).item, let food = ctx.events?.state.food(named: item.name) else {
            return had.map { "Took off \($0.name)." } ?? "No food."
        }
        let size = food.weightless ? nil : food.amountOf(item.amount, item.unit)
        let words = "\(item.name), " + (size.map { "\(Wording.number($0, ctx: ctx)) \(food.unit.rawValue)" } ?? "\(Wording.number(item.amount, ctx: ctx)) \(item.unit.rawValue)\(item.amount == 1 ? "" : "s")")
        return had == nil ? words + "." : "Changed to \(words)."
    }

    public static func words(_ code: RefusalCode) -> String? { foodWords(code) }
}

/// `entry.finish`: taps made outside the app given what their habits usually go with, and guesses whose tap is gone taken
/// back. The phone's own, on open; which ones, `unfinished` and `strays` say, from what the server confirmed.
public enum TapFinish: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var taps: [String]
        public var lost: [String]
        public init(taps: [String], lost: [String]) {
            self.taps = taps
            self.lost = lost
        }
    }

    /// How far back a tap is finished.
    public static let within: TimeInterval = 7 * 24 * 3600

    static func isDue(_ at: Date, _ usual: CoachState.Usual, now: Date) -> Bool {
        at.timeIntervalSince1970 * 1000 > Double(usual.atMs) && now.timeIntervalSince(at) <= within
    }

    /// The entries whose habit has a usual, made since it was set and in the last week, that no item names, that have no meal of
    /// their own and that the coach did not log; oldest first.
    public static func unfinished(_ entries: [Entry], _ meals: [(id: String, meal: Meal)], _ state: CoachState, now: Date) -> [Entry] {
        guard !state.usuals.isEmpty else { return [] }
        let settled = Set(meals.map(\.id)).union(meals.flatMap { $0.meal.items.flatMap { ($0.counts ?? []).map(\.entry) } })
        return entries.filter { e in
            guard !e.locked, EventDesk.isTap(e), !EventDesk.isBeside(e.id, e.viceID), !settled.contains(e.id),
                let goes = state.usual(of: e.viceID)
            else { return false }
            return isDue(e.createdAt.date, goes.usual, now: now)
        }.sorted { ($0.createdAt.date, $0.id) < ($1.createdAt.date, $1.id) }
    }

    /// Taps' meals nobody has touched whose entry is not among `entries`: it was deleted where nothing knew of the meal.
    public static func strays(_ meals: [(id: String, meal: Meal)], _ entries: [Entry]) -> [String] {
        let there = Set(entries.map(\.id))
        return meals.filter { $0.meal.via == .tap && !$0.meal.items.isEmpty && $0.meal.items.allSatisfy(\.guess) && !there.contains($0.id) }.map(\.id)
    }

    public static let id = ActionID("entry.finish")
    public static let policy = ApplyPolicy.uiOnly
    public static let entryPoints: [EntryPoint] = [.route("today")]
    public static let schema = Schema.object(
        properties: [("taps", .array(items: RecordRules.id, maxItems: 500)), ("lost", .array(items: RecordRules.id, maxItems: 500))],
        required: ["taps", "lost"])
    public static let codes: [RefusalCode] = [.shape]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] { [] }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        var desk = try await EventDesk(journal, ctx: ctx, entries: i.taps, meals: i.lost)
        for id in i.lost where desk.meals[id]?.meal.items.allSatisfy(\.guess) == true { desk.removeMeal(id) }
        for id in i.taps {
            guard let e = desk.entries[id], desk.meals[id] == nil, desk.food(id) == nil, let goes = ctx.events?.state.usual(of: e.viceID) else { continue }
            desk.tap(e, goes)
        }
        return try desk.change(sealer)
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String { "Added the usual." }

    public static func words(_ code: RefusalCode) -> String? { foodWords(code) }
}

/// What the person is asked about a food, and what they answered (`count_edits.dart`): `size` of it is each of `habits` by its
/// amount, it is the usual of each in `usual`, and the coach may not see the taps of each in `unshared`.
public struct CountsAnswer: Equatable, Sendable {
    public var size: Double
    public var habits: [CoachState.HabitAmount]
    public var usual: Set<String>
    public var unshared: Set<String>

    /// What `state` holds for `food`; with nothing answered yet, what `fit` ticks, and the one habit it may start as the usual of.
    public init(_ state: CoachState, _ food: CoachState.Food, fit: FoodCounting.Fit = .none) {
        size = food.counts?.size ?? FoodCounting.usualSize(food)
        habits = food.counts?.habits ?? fit.habits.prefix(FoodCounting.most).map { CoachState.HabitAmount(habit: $0, amount: 1) }
        usual = Set(habits.map(\.habit).filter { h in
            state.usual(of: h).map { $0.food.name == food.name } ?? (food.counts == nil && h == fit.lead)
        })
        unshared = Set(state.unshared)
    }

    /// With `habit` counted too, one for `of` of the food, and as its usual; nil when it counts as too many already.
    func counting(_ habit: String, _ of: Double) -> CountsAnswer? {
        if habits.contains(where: { $0.habit == habit }) { return self }
        guard habits.count < FoodCounting.most else { return nil }
        var next = self
        if habits.isEmpty { next.size = of }
        next.habits.append(CoachState.HabitAmount(habit: habit, amount: habits.isEmpty ? 1 : ItemCount.kept(size / of)))
        next.usual.insert(habit)
        return next
    }

    /// `event_service.dart` `answered`: the state once the food called `name` is said to count so.
    func answered(_ s: inout CoachState, _ name: String, at ms: Int64) {
        guard let n = s.foods.firstIndex(where: { FoodRules.same($0.name, name) }) else { return }
        s.foods[n].counts = CoachState.FoodCounts(size: size, habits: habits)
        let food = s.foods[n]
        s.usuals.removeAll { FoodRules.same($0.usual.food, name) && !usual.contains($0.habit) }
        for habit in usual.sorted() {
            let one = Nutrients.figure(size / (habits.first { $0.habit == habit }?.amount ?? 1))
            let (amount, unit): (Double, AmountUnit) =
                one == food.serving ? (1, .serving) : one == food.pack ? (1, .pack) : (one, food.unit == .g ? .g : .ml)
            if let was = s.usuals.first(where: { $0.habit == habit })?.usual, FoodRules.same(was.food, name), was.amount == amount, was.unit == unit { continue }
            s.set(CoachState.Usual(food: food.name, amount: amount, unit: unit, atMs: ms), for: habit)
        }
        let kept = Set(habits.map(\.habit))
        s.unshared = Array(Set(s.unshared.filter { !kept.contains($0) }).union(unshared)).sorted()
    }
}

extension CoachState {
    mutating func set(_ usual: Usual?, for habit: String) {
        if let usual, let n = usuals.firstIndex(where: { $0.habit == habit }) { return usuals[n].usual = usual }
        usuals.removeAll { $0.habit == habit }
        if let usual { usuals.append(HabitUsual(habit: habit, usual: usual)) }
    }
}

/// The write both answers share: the state, then what was logged of the food counted as it now says.
private enum Answering {
    static func write(
        _ action: ActionID, food name: String, meal: String?, in journal: Journal, ctx: ActionContext, sealer: Sealer,
        _ edit: @escaping (inout CoachState) -> Void
    ) async throws -> Change {
        var before: UndoStep?, after = CoachState(), first = false
        try await FoodRules.commit(action, in: journal, ctx: ctx, sealer: sealer) { s in
            before = .restoreFoods(s.foods, usuals: s.usuals, unshared: s.unshared)
            let asked = FoodRules.named(name, in: s.foods)?.counts != nil
            edit(&s)
            first = !asked && FoodRules.named(name, in: s.foods)?.counts != nil
            after = s
        }
        var change = Change(writes: [], refs: [RecordRef(.coachState, ctx.person)], undo: before.map { [$0] })
        // The first answer is what the meals logged before it were waiting for.
        let meals = Set((first ? ctx.events?.logged(name) ?? [] : []) + (meal.map { [$0] } ?? []))
        guard !meals.isEmpty else { return change }
        var desk = try await EventDesk(journal, ctx: ctx, entries: [], meals: meals, foods: after.foods)
        // The taps a meal told to the coach may already be, each with the food it has: only a guess gives way.
        let near = desk.meals.values.filter { $0.meal.via == nil }.flatMap { held in
            let span = EventDesk.span(held.meal, ctx: ctx)
            return (ctx.events?.entries(span.from, span.to) ?? []).map(\.id)
        }
        if !near.isEmpty { desk = try await EventDesk(journal, ctx: ctx, entries: Set(near), meals: meals, foods: after.foods) }
        for id in meals.sorted() { desk.countItems(id, called: name) }
        change.add(try desk.change(sealer))
        return change
    }
}

/// `food.countsAs`: what a saved food counts as, asked once and changed on its page. An empty `habits` means asked, and none.
public enum FoodCountsAs: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var food: String
        /// How much of it, in its own unit, is one.
        public var size: Double
        public var habits: [FoodCountInput]
        public var usual: [String]
        public var unshared: [String]
        /// The meal it was asked from, which counts so too.
        public var mealId: String?

        public init(food: String, _ answer: CountsAnswer, mealId: String? = nil) {
            self.food = food
            size = answer.size
            habits = answer.habits.map { FoodCountInput(habitId: $0.habit, quantity: $0.amount) }
            usual = answer.usual.sorted()
            unshared = answer.unshared.sorted()
            self.mealId = mealId
        }
    }

    public static let id = ActionID("food.countsAs")
    public static let policy = ApplyPolicy.page(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("foods")]
    public static let schema = Schema.object(
        properties: [
            ("food", FoodRules.name), ("size", FoodRules.amount), ("habits", .array(items: FoodCountInput.schema, maxItems: FoodCounting.most)),
            ("usual", .array(items: HabitRules.idSchema, maxItems: FoodCounting.most)), ("unshared", .array(items: HabitRules.idSchema, maxItems: 500)),
            ("mealId", RecordRules.id),
        ], required: ["food", "size", "habits", "usual", "unshared"])
    public static let codes: [RefusalCode] = [.shape, .amount, .inUse, .locked, .long]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        let copy = try await journal.coachState()
        if FoodRules.readOnly(copy) { return [.locked] }
        return copy?.state.food(named: i.food) == nil ? [.inUse] : []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        try await Answering.write(id, food: i.food, meal: i.mealId, in: journal, ctx: ctx, sealer: sealer) { s in
            guard let food = s.food(named: i.food) else { return }
            var answer = CountsAnswer(s, food)
            answer.size = i.size
            answer.habits = i.habits.map { CoachState.HabitAmount(habit: $0.habitId, amount: ItemCount.kept($0.quantity)) }
            answer.usual = Set(i.usual)
            answer.unshared = Set(i.unshared)
            answer.answered(&s, i.food, at: EntryRules.ms(ctx.now))
        }
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String { "Saved for next time." }

    public static func words(_ code: RefusalCode) -> String? { foodWords(code) }
}

/// `food.usual`: what goes with each tap of a habit, or nothing. The food then counts as the habit too, one for that amount,
/// unless it already says (`setHabitUsual`).
public enum FoodUsual: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var habitId: String
        public var food: String?
        public var amount: Double?
        public var unit: String?

        public init(habitId: String, food: String? = nil, amount: Double? = nil, unit: AmountUnit? = nil) {
            self.habitId = habitId
            self.food = food
            self.amount = amount
            self.unit = unit?.rawValue
        }
    }

    public static let id = ActionID("food.usual")
    public static let policy = ApplyPolicy.page(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("habit")]
    public static let schema = Schema.object(
        properties: [
            ("habitId", HabitRules.idSchema), ("food", FoodRules.name), ("amount", FoodRules.amount),
            ("unit", .string(values: ["g", "ml", "serving", "pack"], refusal: .unit)),
        ], required: ["habitId"])
    public static let codes: [RefusalCode] = [.shape, .amount, .unit, .inUse, .locked, .long]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        let copy = try await journal.coachState()
        if FoodRules.readOnly(copy) { return [.locked] }
        guard let name = i.food else { return [] }
        guard copy?.state.food(named: name) != nil else { return [.inUse] }
        return i.amount == nil || i.unit == nil ? [.shape] : []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        let ms = EntryRules.ms(ctx.now)
        return try await Answering.write(id, food: i.food ?? "", meal: nil, in: journal, ctx: ctx, sealer: sealer) { s in
            guard let name = i.food, let amount = i.amount, let unit = i.unit.flatMap(AmountUnit.init(rawValue:)), let food = s.food(named: name) else {
                return s.set(nil, for: i.habitId)
            }
            let now = CountsAnswer(s, food)
            if let size = food.amountOf(amount, unit), let counted = now.counting(i.habitId, size), counted != now { counted.answered(&s, name, at: ms) }
            s.set(CoachState.Usual(food: food.name, amount: amount, unit: unit, atMs: ms), for: i.habitId)
        }
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        let name = Wording.name(try await journal.habit(id: i.habitId))
        return i.food.map { "\($0) goes with \(name)." } ?? "Nothing goes with \(name)."
    }

    public static func words(_ code: RefusalCode) -> String? { foodWords(code) }
}
