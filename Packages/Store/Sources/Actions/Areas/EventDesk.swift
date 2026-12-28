import Foundation
import Store

/// What the actions on one event read beyond the journal's documents, from what the app already follows: nil fields are not
/// known yet.
public struct EventSource: Sendable {
    /// The saved foods and the usuals.
    public var state: CoachState
    /// The meals an entry's change may touch: its own and the one naming it. Nil: look for them.
    public var meals: @Sendable (_ entryID: String) -> Set<String>?
    /// The entries near a meal, which it may already be.
    public var entries: @Sendable (_ from: Date, _ to: Date) -> [Entry]
    /// The meals of the last week with a saved food in them.
    public var logged: @Sendable (_ food: String) -> [String]
    /// When a saved food was last had, in milliseconds.
    public var had: @Sendable (_ food: String) -> Int64? = { _ in nil }

    public init(
        state: CoachState, meals: @escaping @Sendable (String) -> Set<String>? = { _ in nil },
        entries: @escaping @Sendable (Date, Date) -> [Entry] = { _, _ in [] }, logged: @escaping @Sendable (String) -> [String] = { _ in [] }
    ) {
        self.state = state
        self.meals = meals
        self.entries = entries
        self.logged = logged
    }
}

/// Works out what each step of one event does to its documents, entries and meals alike: the amounts, the entries a meal makes
/// and takes, and the strength each gets from its item (`docs/fitness/one-event.md` on `master`; `event_desk.dart`). Both apps
/// write the same documents for the same step, since a person may use either.
struct EventDesk {
    /// How far apart a tap and what the coach was told may be and still be one.
    static let matchWithin: TimeInterval = 2 * 3600

    struct Held {
        /// Nil for one not written yet.
        var record: SealedRecord?
        var content: JSONObject
        var meal: Meal
        var createdAt: Timestamp
    }

    /// A habit an item counts as, and the entry it already is, when that is known.
    struct Wanted {
        var habit: String
        var amount: Double
        var entry: String? = nil
        var tags: [String]? = nil
        var note: String? = nil

        init(_ h: CoachState.HabitAmount) { (habit, amount) = (h.habit, h.amount) }
        init(_ c: MealCountInput) { (habit, amount, entry, tags, note) = (c.habitId, ItemCount.kept(c.quantity), c.entry, c.tags, c.note) }
    }

    /// What each of `items` was given to count as, by its place.
    static func wanted(_ items: [MealItemInput]) -> [Int: [Wanted]] {
        var out: [Int: [Wanted]] = [:]
        for (n, item) in items.enumerated() { out[n] = item.counts?.map(Wanted.init) }
        return out
    }

    let ctx: ActionContext
    let habits: [Habit]
    let foods: [CoachState.Food]
    private(set) var entries: [String: Entry] = [:]
    private(set) var meals: [String: Held] = [:]
    private var wasEntries: [String: Entry?] = [:]
    private var wasMeals: [String: Held?] = [:]
    private var touched: [RecordRef] = []
    /// Entries one step has given to an item, so none of its others takes them.
    private var claimed: Set<String> = []

    /// `foods` over the state's own, for a food just saved.
    init(ctx: ActionContext, habits: [Habit], foods: [CoachState.Food]? = nil) {
        self.ctx = ctx
        self.habits = habits
        self.foods = foods ?? ctx.events?.state.foods ?? []
    }

    /// With the meals `entries` belong to, `meals`, and every entry any of them names.
    init(
        _ journal: Journal, ctx: ActionContext, entries ids: some Sequence<String>, meals more: some Sequence<String> = [],
        foods: [CoachState.Food]? = nil
    ) async throws {
        self.init(ctx: ctx, habits: try await journal.habits(), foods: foods)
        var wanted = Set(more), named = Set(ids)
        for id in ids {
            // An entry that came with a tap is named by the tap's meal.
            wanted.formUnion(ctx.events?.meals(id) ?? [id, String(id.prefix { $0 != "-" })])
        }
        for id in wanted {
            guard let (record, content, meal) = try await MealRules.existing(id, in: journal) else { continue }
            meals[id] = Held(record: record, content: content, meal: meal, createdAt: record.createdAt)
            named.formUnion(meal.items.flatMap { ($0.counts ?? []).map(\.entry) })
        }
        for id in named { if let entry = try await journal.entry(id: id), !entry.locked { entries[id] = entry } }
    }

    /// Entries it may match a meal against.
    mutating func beside(_ near: [Entry]) { for e in near where !e.locked && entries[e.id] == nil { entries[e.id] = e } }

    // MARK: Documents

    private mutating func put(_ to: Entry) {
        let was = entries[to.id]
        guard was != to else { return }
        if wasEntries[to.id] == nil {
            wasEntries.updateValue(was, forKey: to.id)
            touched.append(RecordRef(.activities, to.id))
        }
        entries[to.id] = to
    }

    private mutating func drop(_ id: String) {
        guard let was = entries.removeValue(forKey: id) else { return }
        if wasEntries[id] == nil {
            wasEntries.updateValue(was, forKey: id)
            touched.append(RecordRef(.activities, id))
        }
    }

    private mutating func write(_ id: String, _ to: Meal?, createdAt: Timestamp? = nil) {
        let was = meals[id]
        guard was != nil || to != nil else { return }
        if wasMeals[id] == nil {
            wasMeals.updateValue(was, forKey: id)
            touched.append(RecordRef(.meals, id))
        }
        guard let to else { return meals[id] = nil }
        meals[id] = Held(
            record: was?.record, content: Self.content(to, over: was?.content), meal: to,
            createdAt: was?.createdAt ?? createdAt ?? Timestamp(date: ctx.now))
    }

    /// `meal` as stored, keys a later build put on it and its items kept.
    private static func content(_ meal: Meal, over old: JSONObject?) -> JSONObject {
        guard var o = old else { return meal.json }
        for (k, v) in meal.json where k != "items" { o[k] = v }
        var had = (o["items"]?.array ?? []).compactMap(\.object)
        o["items"] = .array(meal.items.map { item in
            guard let at = had.firstIndex(where: { $0["name"]?.string == item.name }) else { return .object(item.json) }
            var next = had.remove(at: at)
            for k in ["food", "counts", "guess"] { next[k] = nil }
            for (k, v) in item.json { next[k] = v }
            return .object(next)
        })
        return o
    }

    /// Everything done here as one change with one Undo, entries before meals. `except`: an entry its caller writes.
    func change(_ sealer: Sealer, except: String? = nil) throws -> Change {
        var out = Change(writes: [], refs: [], undo: [])
        func add(_ write: DocumentWrite, _ undo: UndoStep) {
            out.writes.append(write)
            out.refs.append(RecordRef(write.collection, write.id))
            out.undo?.append(undo)
        }
        for ref in touched where ref.collection == .activities && ref.id != except {
            switch (wasEntries[ref.id] ?? nil, entries[ref.id]) {
            case (nil, let now?):
                add(try Writes.createEntry(
                    id: now.id, ownerID: now.ownerID, viceID: now.viceID, measure: StoredMeasure(quantity: Int(now.quantity), amount: now.amount),
                    at: now.createdAt, content: now.content, sealer: sealer), .deleteEntry(id: now.id))
            case (let was?, nil):
                add(Writes.delete(.activities, id: was.id), .recreateEntry(was))
            case (let was?, let now?):
                let measure = was.quantity != now.quantity || was.amount != now.amount
                let time = was.createdAt != now.createdAt, content = was.content != now.content
                guard measure || time || content else { continue }
                add(try Writes.updateEntry(
                    id: now.id, measure: measure ? StoredMeasure(quantity: Int(now.quantity), amount: now.amount) : nil,
                    createdAt: time ? now.createdAt.date : nil, content: content ? now.content : nil, sealer: sealer),
                    .restoreEntry(previous: was, measure: measure, time: time, content: content))
            case (nil, nil): continue
            }
        }
        for ref in touched where ref.collection == .meals {
            switch (wasMeals[ref.id] ?? nil, meals[ref.id]) {
            case (nil, let now?):
                guard MealRules.readable(now.content) else { throw WriteRefusal.tooLarge }
                add(try Writes.createRecord(.meals, id: ref.id, ownerID: ctx.person, at: now.createdAt, content: now.content, sealer: sealer),
                    .deleteRecord(ref))
            case (let was?, nil):
                guard let record = was.record else { continue }
                add(Writes.delete(.meals, id: ref.id), .restoreRecord(record, exists: false))
            case (let was?, let now?):
                guard let record = was.record, was.content != now.content else { continue }
                guard MealRules.readable(now.content) else { throw WriteRefusal.tooLarge }
                add(try Writes.updateRecord(.meals, id: ref.id, content: now.content, sealer: sealer), .restoreRecord(record, exists: true))
            case (nil, nil): continue
            }
        }
        return out
    }

    // MARK: Reading

    /// The item that names entry `id`.
    func food(_ id: String) -> (meal: String, index: Int, item: MealItem)? {
        for (key, held) in meals.sorted(by: { $0.key < $1.key }) {
            if let at = held.meal.items.firstIndex(where: { ($0.counts ?? []).contains { $0.entry == id } }) { return (key, at, held.meal.items[at]) }
        }
        return nil
    }

    private func habit(_ id: String) -> Habit? { habits.first { $0.id == id } }

    /// The id of the entry that a tap `entry` makes for another `habit`, so two devices finishing it write one.
    static func besideID(_ entry: String, _ habit: String) -> String { "\(entry)-\(habit.prefix(8))" }

    /// Whether `id` is one `besideID` gave an entry of `habit`: it came with a tap, and is never completed or matched alone.
    static func isBeside(_ id: String, _ habit: String) -> Bool {
        guard let dash = id.firstIndex(of: "-"), dash > id.startIndex else { return false }
        return id == besideID(String(id[..<dash]), habit)
    }

    static func isTap(_ e: Entry) -> Bool { e.content.loggedVia != .coach && e.content.loggedVia != .food }

    // MARK: Amounts

    static func counting(_ e: Entry, _ to: Double) -> Entry {
        let measure = EntryRules.measure(to).stored(keepAmount: e.amount != nil)
        var next = e
        next.quantity = Int64(measure.quantity)
        next.amount = measure.amount
        return next
    }

    /// `counts` for the same thing in another amount: a serving or a pack scales them, and so does going back to one; g or ml
    /// leaves them, for a smaller can is still one.
    func rescaled(_ counts: [ItemCount], _ was: MealItem, _ now: MealItem) -> [ItemCount] {
        if now.unit == .g || now.unit == .ml { return counts }
        let food = FoodRules.named(was.name, in: foods)
        let before = was.unit == now.unit ? was.amount : food?.amountOf(was.amount, was.unit)
        let after = was.unit == now.unit ? now.amount : food?.amountOf(now.amount, now.unit)
        guard let before, let after else { return counts }
        return counts.map { ItemCount(habit: $0.habit, amount: ItemCount.kept($0.amount * after / before), entry: $0.entry) }
    }

    /// The strength one of a habit has, where `amount` of it held `n`: mg, or percent of the habit's serving.
    static func strength(_ s: HabitStrength, _ n: Nutrients, _ amount: Double) -> Double? {
        func within(_ v: Double, _ most: Double) -> Double? {
            let kept = (v * 100).rounded() / 100
            return kept.isFinite && kept > 0 && kept <= most ? kept : nil
        }
        if s.unit == .mg { return n.values[.caffeineMg].flatMap { within($0 / amount, Limits.maxCaffeineMg) } }
        guard let g = n.values[.alcoholG], let serving = s.servingMl else { return nil }
        return within(g / amount / OneEvent.pureAlcoholGramsPerMl / serving * 100, Limits.maxAbv)
    }

    /// `e` with the strength `item` gives one of its habit. `was`: the item it had before, whose strength goes with it. A guess
    /// never replaces one the person typed.
    private func strong(_ e: Entry, _ item: MealItem, was: MealItem? = nil) -> Entry {
        guard let s = habit(e.viceID)?.strength else { return e }
        let own = s.unit == .mg ? e.content.caffeineMg : e.content.abv
        var to = Self.strength(s, item.nutrients, OneEvent.value(e))
        if item.guess, own != nil { to = own }
        if to == nil {
            let before = own == nil ? nil : was.flatMap { was in
                (was.counts ?? []).first { $0.entry == e.id }.flatMap { Self.strength(s, was.nutrients, $0.amount) }
            }
            to = before != nil && before == own ? nil : own
        }
        guard to != own else { return e }
        var next = e
        if s.unit == .mg { next.content.caffeineMg = to } else { next.content.abv = to }
        return next
    }

    private func made(_ id: String, _ habit: String, _ amount: Double, at: Timestamp, via: LoggedVia?, writtenAtMs: Int64? = nil, zone: String? = nil) -> Entry {
        var content = EntryContent(JSONObject(), keepRest: false)
        content.zone = zone ?? ctx.timeZone.identifier
        content.writtenAtMs = writtenAtMs ?? EntryRules.ms(ctx.now)
        content.loggedVia = via
        return Entry(
            id: id, viceID: habit, measure: EntryRules.measure(ItemCount.kept(amount)).stored(), ownerID: ctx.person, createdAt: at, content: content)
    }

    // MARK: Taps

    /// A tap `e`, with what its habit usually goes with; the entry alone when nothing does or it is more than an item may be.
    mutating func tap(_ e: Entry, _ goes: (usual: CoachState.Usual, food: CoachState.Food)?) {
        guard let goes, var item = FoodCounting.eaten(goes.food, Nutrients.figure(goes.usual.amount * OneEvent.value(e)), Self.unit(goes)) else { return put(e) }
        item.guess = true
        eat(e, item)
    }

    /// A food saved again by the other measure keeps its usual's figure.
    private static func unit(_ goes: (usual: CoachState.Usual, food: CoachState.Food)) -> AmountUnit {
        guard goes.usual.unit == .g || goes.usual.unit == .ml else { return goes.usual.unit }
        return goes.food.unit == .g ? .g : .ml
    }

    /// `item` as the tap `e`'s food: its own count is what was tapped.
    private mutating func eat(_ e: Entry, _ item: MealItem) {
        let named = food(e.id), was = named?.item
        var eaten = item
        let counts = beside(e, item, was)
        eaten.counts = counts
        put(strong(e, eaten, was: was))
        for c in counts where c.entry != e.id {
            let there = entries[c.entry].map { Self.counting($0, c.amount) }
                ?? made(c.entry, c.habit, c.amount, at: e.createdAt, via: e.content.loggedVia, writtenAtMs: e.content.writtenAtMs, zone: e.content.zone)
            put(strong(there, eaten, was: was))
        }
        dropLeft(was, counts)
        if let named, var m = meals[named.meal]?.meal {
            if m.via == .tap, m.items.count == 1 { m.text = eaten.name }
            m.items[named.index] = eaten
            return write(named.meal, m)
        }
        write(e.id, tapped(e, text: eaten.name, items: [eaten]), createdAt: e.createdAt)
    }

    private func tapped(_ e: Entry, text: String, items: [MealItem]) -> Meal {
        Meal(
            day: ctx.day(of: e.createdAt.date).text, time: MealRules.clock(e.createdAt.date, ctx: ctx), text: text, items: items,
            atMs: e.content.writtenAtMs ?? EntryRules.ms(e.createdAt.date), via: .tap)
    }

    /// The entries `item` counts as beside the tap `e`, those of `was` kept for the habits they share.
    private func beside(_ e: Entry, _ item: MealItem, _ was: MealItem?) -> [ItemCount] {
        let had = Dictionary((was?.counts ?? []).map { ($0.habit, $0.entry) }, uniquingKeysWith: { a, _ in a })
        return [ItemCount(habit: e.viceID, amount: OneEvent.value(e), entry: e.id)]
            + (asFood(item) ?? []).filter { $0.habit != e.viceID }.map {
                ItemCount(habit: $0.habit, amount: $0.amount, entry: had[$0.habit] ?? freeBeside(e.id, $0.habit))
            }
    }

    private func freeBeside(_ entry: String, _ habit: String) -> String {
        let id = Self.besideID(entry, habit)
        return entries[id].map { $0.viceID == habit } ?? true ? id : ctx.newID()
    }

    private mutating func dropLeft(_ was: MealItem?, _ kept: [ItemCount]) {
        for c in was?.counts ?? [] where !kept.contains(where: { $0.entry == c.entry }) { drop(c.entry) }
    }

    /// The food entry `id` was: `item`, or none.
    mutating func setFood(_ id: String, _ item: MealItem?) {
        guard let e = entries[id] else { return }
        if let item { return eat(e, item) }
        let named = food(id)
        if let named {
            var bare = named.item
            bare.nutrients = Nutrients()
            bare.counts = nil
            bare.guess = false
            put(strong(e, bare, was: named.item))
            dropLeft(named.item, [ItemCount(habit: e.viceID, amount: 1, entry: id)])
            let alone = meals[named.meal]?.meal.items.count == 1
            if named.meal != id || !alone { without(named.meal, named.index) }
            if named.meal == id, !alone { return }
        }
        // Says so, or the next open would give it the usual again.
        var none = meals[id]?.meal ?? tapped(e, text: named?.item.name ?? "No food", items: [])
        none.items = []
        none.via = .tap
        write(id, none, createdAt: e.createdAt)
    }

    // MARK: Told and picked

    /// What `x` counts as by its food; nil when that was never asked.
    private func asFood(_ x: MealItem) -> [CoachState.HabitAmount]? {
        guard x.saved, let food = FoodRules.named(x.name, in: foods), let of = food.amountOf(x.amount, x.unit) else { return nil }
        return FoodCounting.bySaying(food, of, habits)
    }

    /// A meal with an entry for each habit its items count as, or the entry each already is. `via`: how those are said to have
    /// been logged.
    mutating func log(_ meal: Meal, wanted: [Int: [Wanted]], via: LoggedVia) {
        claimed = []
        let (at, known) = when(meal)
        var out = meal, pool: [String: [String]] = [:]
        for (n, item) in meal.items.enumerated() {
            out.items[n] = count(item, wanted[n], at: at, known: known, match: false, via: via, pool: &pool)
        }
        // A change to either finds the other.
        let first = out.items.lazy.flatMap { $0.counts ?? [] }.first { wasEntries[$0.entry] == .some(nil) }?.entry
        write(first ?? ctx.newID(), out, createdAt: Timestamp(date: ctx.now))
    }

    /// More things of the meal entry `id` belongs to, told with it.
    mutating func add(_ items: [MealItem], wanted: [Int: [Wanted]], to id: String, text: String) {
        guard let named = food(id)?.meal, var m = meals[named]?.meal else { return }
        claimed = [id]
        let (at, known) = when(m)
        var pool: [String: [String]] = [:]
        m.text = text
        for (n, item) in items.enumerated() { m.items.append(count(item, wanted[n], at: at, known: known, match: false, via: .food, pool: &pool)) }
        write(named, m)
    }

    /// When a meal was eaten, for its entries, and whether that was said.
    private func when(_ m: Meal) -> (Timestamp, Bool) {
        let at = Timestamp(date: MealCountAs.at(m, ctx: ctx))
        return (at, m.time != nil || m.day == ctx.today.text)
    }

    /// `x` with an entry for each of `wanted`: one of `pool`, a tap it matches, or a new one.
    private mutating func count(
        _ x: MealItem, _ wanted: [Wanted]?, at: Timestamp, known: Bool, match: Bool, via: LoggedVia?, pool: inout [String: [String]],
        was: MealItem? = nil
    ) -> MealItem {
        guard let wanted else { return x }
        var counts: [ItemCount] = [], left: [Wanted] = [], loose: [String] = [], fresh: [String: Entry] = [:]
        func take(_ habit: String) -> String? {
            while let id = pool[habit]?.first {
                pool[habit]?.removeFirst()
                if entries[id] != nil, !claimed.contains(id) { return id }
            }
            return nil
        }
        for h in wanted {
            if let id = h.entry, entries[id]?.viceID == h.habit, !claimed.contains(id) {
                loose += release(id, &pool)
                claimed.insert(id)
                counts.append(ItemCount(habit: h.habit, amount: h.amount, entry: id))
                continue
            }
            if let id = take(h.habit) {
                claimed.insert(id)
                counts.append(ItemCount(habit: h.habit, amount: h.amount, entry: id))
                continue
            }
            let taps = match ? matching(h, at.date, known) : []
            for (e, amount) in taps {
                loose += release(e.id, &pool)
                claimed.insert(e.id)
                counts.append(ItemCount(habit: h.habit, amount: amount, entry: e.id))
            }
            if taps.isEmpty { left.append(h) }
        }
        for h in left {
            if let id = take(h.habit) {
                claimed.insert(id)
                counts.append(ItemCount(habit: h.habit, amount: h.amount, entry: id))
                continue
            }
            var e = made(ctx.newID(), h.habit, h.amount, at: at, via: via)
            e.content.triggers = h.tags ?? []
            e.content.note = h.note.flatMap { $0.isEmpty ? nil : $0 }
            fresh[e.id] = e
            claimed.insert(e.id)
            counts.append(ItemCount(habit: h.habit, amount: h.amount, entry: e.id))
        }
        var eaten = x
        eaten.counts = counts
        eaten.guess = false
        for c in counts { if let e = fresh[c.entry] ?? entries[c.entry] { put(strong(Self.counting(e, c.amount), eaten, was: was)) } }
        for id in loose where !claimed.contains(id) { drop(id) }
        return eaten
    }

    /// The taps `h` is, nearest first: as many as make it up, or the nearest alone, which then counts what the item does.
    private func matching(_ h: Wanted, _ at: Date, _ known: Bool) -> [(Entry, Double)] {
        func apart(_ e: Entry) -> TimeInterval { abs(e.createdAt.date.timeIntervalSince(at)) }
        let near = entries.values.filter { e in
            guard e.viceID == h.habit, !claimed.contains(e.id), !Self.isBeside(e.id, e.viceID) else { return false }
            guard known ? apart(e) <= Self.matchWithin : ctx.day(of: e.createdAt.date) == ctx.day(of: at) else { return false }
            return food(e.id).map { $0.item.guess && $0.meal == e.id } ?? true
        }.sorted { (apart($0), $0.id) < (apart($1), $1.id) }
        guard let first = near.first else { return [] }
        var taken: [(Entry, Double)] = [], left = h.amount
        for e in near where left >= 0.01 {
            let n = OneEvent.value(e)
            if n > left + 0.005 { continue }
            taken.append((e, n))
            left -= n
        }
        if taken.isEmpty { return [(first, h.amount)] }
        if left >= 0.01 { taken[0].1 = ItemCount.kept(taken[0].1 + left) }
        return taken
    }

    /// Takes the tap `id`'s own guessed meal away; the entries that came with it go to `pool`, and are returned for what
    /// nothing then claims to be dropped.
    private mutating func release(_ id: String, _ pool: inout [String: [String]]) -> [String] {
        guard let own = meals[id]?.meal, own.items.allSatisfy(\.guess) else { return [] }
        var came: [String] = []
        for c in own.items.flatMap({ $0.counts ?? [] }) where c.entry != id {
            pool[c.habit, default: []].append(c.entry)
            came.append(c.entry)
        }
        write(id, nil)
        return came
    }

    // MARK: What the person changes

    /// Meal `id` with `to` in its place: what its items counted as stays with the item that stands for each. `wanted`: what a
    /// new item was said to count as.
    mutating func fix(_ id: String, _ to: Meal, wanted: [Int: [Wanted]]) {
        guard let held = meals[id]?.meal else { return }
        claimed = []
        let moved = held.day != to.day || held.time != to.time
        guard to.items != held.items else {
            write(id, to)
            if moved { follow(to) }
            return
        }
        let tap = held.via == .tap
        var pool: [String: [String]] = [:], stands: [Int: MealItem] = [:]
        for old in held.items where !(old.counts ?? []).isEmpty {
            var at = to.items.firstIndex { $0.name.lowercased() == old.name.lowercased() }
            if let n = at, stands[n] != nil { at = nil }
            if at == nil, held.items.count == 1, tap || to.items.count == 1 {
                let ownWay = !tap && to.items.count == 1 && wanted[0] != nil
                if !ownWay, !to.items.isEmpty { at = 0 }
            }
            if let at { stands[at] = old } else { for c in old.counts ?? [] { pool[c.habit, default: []].append(c.entry) } }
        }
        let (at, known) = when(to)
        var next = to
        for (n, item) in to.items.enumerated() {
            guard let old = stands[n] else {
                let via: LoggedVia? = tap ? entries[id]?.content.loggedVia : held.via == .food ? .food : .coach
                next.items[n] = count(item, wanted[n], at: at, known: known, match: false, via: via, pool: &pool)
                continue
            }
            var eaten = item
            // The same thing left as it was is still only a guess.
            eaten.guess = old.guess && old.amount == item.amount && old.unit == item.unit && old.name == item.name
            eaten.counts = rescaled(old.counts ?? [], old, item)
            recount(eaten, old)
            next.items[n] = eaten
        }
        for e in pool.values.joined() where !(tap && e == id) && !claimed.contains(e) { drop(e) }
        write(id, next)
        if moved { follow(next) }
    }

    /// The entries `item` names, counting what it says.
    private mutating func recount(_ item: MealItem, _ was: MealItem) {
        for c in item.counts ?? [] { if let e = entries[c.entry] { put(strong(Self.counting(e, c.amount), item, was: was)) } }
    }

    /// `m`'s entries, when its day or time became another. With no time given each keeps its own, on the new day.
    private mutating func follow(_ m: Meal) {
        for c in m.items.flatMap({ $0.counts ?? [] }) {
            guard var e = entries[c.entry] else { continue }
            let own = MealRules.clock(e.createdAt.date, ctx: ctx)
            var timed = m
            timed.time = m.time ?? own
            let at = MealCountAs.at(timed, ctx: ctx)
            guard MealRules.clock(at, ctx: ctx) != own || ctx.day(of: at) != ctx.day(of: e.createdAt.date) else { continue }
            e.createdAt = Timestamp(date: at)
            put(e)
        }
    }

    private mutating func without(_ id: String, _ index: Int) {
        guard var m = meals[id]?.meal else { return }
        m.items.remove(at: index)
        write(id, m.items.isEmpty ? nil : m)
    }

    mutating func removeMeal(_ id: String) {
        for item in meals[id]?.meal.items ?? [] { dropLeft(item, []) }
        write(id, nil)
    }

    /// Entry `id` deleted, with the item it was and that item's other entries: the meal's other items stay.
    mutating func removeEntry(_ id: String) {
        let named = food(id)
        drop(id)
        if let named {
            dropLeft(named.item, [])
            without(named.meal, named.index)
        } else if let own = meals[id]?.meal, own.via == .tap, own.items.isEmpty {
            write(id, nil)
        }
    }

    /// Entry `to`, which the person changed, its food and what came with it kept in step. Only its own meal moves with it.
    mutating func editEntry(_ to: Entry) {
        guard let was = entries[to.id] else { return }
        let named = food(to.id)
        put(to)
        if var own = meals[to.id]?.meal, was.createdAt.seconds / 60 != to.createdAt.seconds / 60 {
            for c in own.items.flatMap({ $0.counts ?? [] }) where c.entry != to.id {
                guard var e = entries[c.entry] else { continue }
                e.createdAt = to.createdAt
                put(e)
            }
            own.day = ctx.day(of: to.createdAt.date).text
            own.time = MealRules.clock(to.createdAt.date, ctx: ctx)
            write(to.id, own)
        }
        let by = OneEvent.value(to) / OneEvent.value(was)
        guard let named, by.isFinite, abs(by - 1) >= 1e-9 else { return }
        let amount = Nutrients.figure(named.item.amount * by)
        guard amount > 0, amount <= 5000, var m = meals[named.meal]?.meal else { return }
        var eaten = named.item
        eaten.nutrients = eaten.nutrients.scaled(amount / eaten.amount)
        eaten.amount = amount
        eaten.counts = eaten.counts?.map {
            ItemCount(habit: $0.habit, amount: ItemCount.kept($0.entry == to.id ? OneEvent.value(to) : $0.amount * by), entry: $0.entry)
        }
        for c in eaten.counts ?? [] where c.entry != to.id { if let e = entries[c.entry] { put(Self.counting(e, c.amount)) } }
        m.items[named.index] = eaten
        write(named.meal, m)
    }

    /// The items of meal `id` called `name` count as the food now says, asked after it was logged. The entries they named go to
    /// those habits first, and one left over goes unless it was a tap.
    mutating func countItems(_ id: String, called name: String) {
        guard let held = meals[id]?.meal else { return }
        for (n, x) in held.items.enumerated() where x.saved && FoodRules.same(x.name, name) {
            guard let counted = asFood(x) else { continue }
            if held.via == .tap, let e = entries[id] {
                eat(e, x)
                continue
            }
            claimed = []
            var pool: [String: [String]] = [:]
            for c in x.counts ?? [] { pool[c.habit, default: []].append(c.entry) }
            let (at, known) = when(held)
            let eaten = count(
                x, counted.map(Wanted.init), at: at, known: known, match: held.via == nil, via: held.via == nil ? .coach : .food, pool: &pool, was: x)
            for e in pool.values.joined() where !claimed.contains(e) {
                if let there = entries[e], !Self.isTap(there) { drop(e) }
            }
            guard var m = meals[id]?.meal else { return }
            m.items[n] = eaten
            write(id, m)
        }
    }

    /// The times whose entries `m` may already be.
    static func span(_ m: Meal, ctx: ActionContext) -> (from: Date, to: Date) {
        if m.time == nil, m.day != ctx.today.text, let day = DayKey(parsing: m.day) {
            return (day.start(ctx.calendar), day.adding(days: 1).start(ctx.calendar))
        }
        let at = MealCountAs.at(m, ctx: ctx)
        return (at.addingTimeInterval(-matchWithin), at.addingTimeInterval(matchWithin + 60))
    }
}

private extension DayKey {
    func start(_ calendar: Calendar) -> Date { calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? .distantPast }
}
