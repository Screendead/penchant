import Foundation

// The coach state's nested records, ported from lib/train/coach/coach_state.dart (PurchaseRecord, UndoRecord,
// MealUndo), actions.dart (SuggestPurchase), block.dart (TrainingBlock), lib/train/food/food.dart and counts.dart
// (Food, Usual, FoodCounts) and lib/one_event/event_change.dart (EntryRecord, EntryChange). Each reader returns nil
// where Dart's returns null, and each writer keeps Dart's `toJson` key order and omitted keys.

extension CoachState {
    // MARK: Purchases

    public enum PurchaseStatus: String, Sendable { case open, bought, declined }

    /// `SuggestPurchase` as a purchase record holds it, without its `type`.
    public struct SuggestPurchase: Equatable, Sendable {
        public var item: String
        public var why: String
        public var basis: String
        public var costLow: Int64
        public var costHigh: Int64
        /// ISO 4217, "GBP".
        public var currency: String
        public var url: String?
        public var price: Double?

        /// `SuggestPurchase._read`.
        static func read(_ m: JSONObject) -> SuggestPurchase? {
            guard let item = CoachRead.text(m["item"], 80), let why = CoachRead.text(m["why"], 400),
                let basis = CoachRead.text(m["basis"], 200), let low = CoachRead.int(m["costLow"], 0, 100_000),
                let high = CoachRead.int(m["costHigh"], 0, 100_000), low <= high,
                let currency = matches(m["currency"], /[A-Z]{3}/)
            else { return nil }
            if [item, why, basis].contains(where: hasLink) { return nil }
            var url: String?
            if given(m["url"]) {
                guard let s = m["url"]?.string, linkReads(s) else { return nil }
                url = s
            }
            var price: Double?
            if given(m["price"]) {
                guard let p = m["price"]?.number, p.isFinite, p >= 0, p <= 100_000 else { return nil }
                price = p
            }
            return SuggestPurchase(
                item: item, why: why, basis: basis, costLow: low, costHigh: high, currency: currency, url: url,
                price: price)
        }

        var json: JSONObject {
            var o = JSONObject()
            o["item"] = .string(item)
            o["why"] = .string(why)
            o["basis"] = .string(basis)
            o["costLow"] = .int(costLow)
            o["costHigh"] = .int(costHigh)
            o["currency"] = .string(currency)
            if let url { o["url"] = .string(url) }
            if let price { o["price"] = .double(price) }
            return o
        }

        /// `_link`: `https?://|www\.` anywhere, ASCII case ignored (a non-unicode Dart RegExp folds no other
        /// character onto ASCII).
        static func hasLink(_ s: String) -> Bool {
            let lower = String(
                String.UnicodeScalarView(
                    s.unicodeScalars.map { $0.value >= 0x41 && $0.value <= 0x5A ? Unicode.Scalar($0.value + 32)! : $0 })
            )
            return ["http://", "https://", "www."].contains { scalarsContain(lower, $0) }
        }

        /// `linkReads`: at most 500 UTF-16 units, `^https://[^\s/]+\.\S*$` with JavaScript's `\s`, and no control
        /// or format character.
        static func linkReads(_ s: String) -> Bool {
            guard DartText.length(s) <= 500, !DartText.hasControlOrFormat(s) else { return false }
            let all = Array(s.unicodeScalars)
            let head = Array("https://".unicodeScalars)
            guard all.count > head.count, Array(all.prefix(head.count)) == head else { return false }
            let rest = all.dropFirst(head.count)
            guard !rest.contains(where: DartText.isRegexSpace) else { return false }
            let slash = rest.firstIndex(of: "/") ?? rest.endIndex
            return rest[rest.startIndex..<slash].dropFirst().contains(".")
        }
    }

    public struct PurchaseRecord: Equatable, Sendable {
        /// `p<n>`.
        public var id: String
        public var suggestion: SuggestPurchase
        public var atMs: Int64
        public var status: PurchaseStatus

        static func read(_ v: JSONValue) -> PurchaseRecord? {
            let m = CoachRead.map(v)
            guard let id = matches(m["id"], /p[0-9]{1,6}/), let at = CoachRead.instant(m["at"]),
                let s = SuggestPurchase.read(m)
            else { return nil }
            return PurchaseRecord(id: id, suggestion: s, atMs: at, status: CoachRead.named(m["status"]) ?? .open)
        }

        var json: JSONObject {
            var o = suggestion.json
            o["id"] = .string(id)
            o["at"] = .int(atMs)
            o["status"] = .string(status.rawValue)
            return o
        }
    }

    // MARK: Undos

    /// `EntryRecord`: an entry as an event holds it.
    public struct EntryRecord: Equatable, Sendable {
        public var id: String
        public var habit: String
        public var quantity: Int64
        public var amount: Double?
        public var atMs: Int64
        public var content: EntryContent

        static func read(_ v: JSONValue?) -> EntryRecord? {
            let m = CoachRead.map(v)
            guard let id = CoachRead.text(m["id"], 200), let habit = CoachRead.text(m["habit"], 128),
                let quantity = CoachRead.int(m["quantity"], 1, 1 << 40), let at = CoachRead.instant(m["at"])
            else { return nil }
            let amount = m["amount"]?.number.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
            return EntryRecord(
                id: id, habit: habit, quantity: quantity, amount: amount, atMs: at,
                content: EntryContent(CoachRead.map(m["content"]), keepRest: false))
        }

        /// With `content` false, only what says whether it has changed since.
        func json(content withContent: Bool) -> JSONObject {
            var o = JSONObject()
            o["id"] = .string(id)
            o["habit"] = .string(habit)
            o["quantity"] = .int(quantity)
            if let amount { o["amount"] = numberOut(amount) }
            o["at"] = .int(atMs)
            if withContent { o["content"] = .object(content.content) }
            return o
        }
    }

    /// One entry made (`was` nil), deleted (`now` nil) or changed.
    public struct EntryChange: Equatable, Sendable {
        public var was: EntryRecord?
        public var now: EntryRecord?

        static func read(_ v: JSONValue) -> EntryChange? {
            let m = CoachRead.map(v)
            let was = EntryRecord.read(m["was"]), now = EntryRecord.read(m["now"])
            return was == nil && now == nil ? nil : EntryChange(was: was, now: now)
        }

        var json: JSONObject {
            var o = JSONObject()
            if let was { o["was"] = .object(was.json(content: true)) }
            if let now { o["now"] = .object(now.json(content: false)) }
            return o
        }
    }

    /// A tap's own meal an action took away, as it was (Dart's `MealWrite` as `_tapIn` reads it).
    public struct MealTap: Equatable, Sendable {
        public var doc: String
        public var createdAtMs: Int64
        public var was: Meal

        static func read(_ v: JSONValue) -> MealTap? {
            let m = CoachRead.map(v)
            guard let doc = CoachRead.text(m["doc"], 128), let at = CoachRead.instant(m["createdAt"]),
                let was = Meal.read(m["was"] ?? .null)
            else { return nil }
            return MealTap(doc: doc, createdAtMs: at, was: was)
        }

        var json: JSONObject {
            JSONObject(["doc": .string(doc), "createdAt": .int(createdAtMs), "was": .object(was.json)])
        }
    }

    /// `EventChange` as `MealUndo.changeIn` reads it and `changeOut` writes it.
    public struct EventChange: Equatable, Sendable {
        public var entries: [EntryChange] = []
        public var taps: [MealTap] = []

        public var isEmpty: Bool { entries.isEmpty && taps.isEmpty }

        static func read(_ m: JSONObject) -> EventChange {
            EventChange(
                entries: CoachRead.listOf(m["entries"], EntryChange.read), taps: CoachRead.listOf(m["taps"], MealTap.read))
        }

        var json: JSONObject {
            var o = JSONObject()
            if !entries.isEmpty { o["entries"] = .array(entries.map { .object($0.json) }) }
            if !taps.isEmpty { o["taps"] = .array(taps.map { .object($0.json) }) }
            return o
        }
    }

    /// What one applied action did to one `meals` document.
    public struct MealUndo: Equatable, Sendable {
        public var doc: String
        public var createdAtMs: Int64
        /// The meal before; nil when the action logged it.
        public var was: Meal?
        /// `mealMark` of what the action made of it; nil when it deleted it.
        public var now: String?
        public var beside: EventChange

        static func read(_ v: JSONValue?) -> MealUndo? {
            let m = CoachRead.map(v)
            let was = Meal.read(m["was"] ?? .null)
            guard let doc = CoachRead.text(m["doc"], 128), let at = CoachRead.instant(m["createdAt"]),
                !given(m["was"]) || was != nil
            else { return nil }
            return MealUndo(
                doc: doc, createdAtMs: at, was: was, now: CoachRead.text(m["now"], 64), beside: EventChange.read(m))
        }

        var json: JSONObject {
            var o = JSONObject(["doc": .string(doc), "createdAt": .int(createdAtMs)])
            if let was { o["was"] = .object(was.json) }
            if let now { o["now"] = .string(now) }
            for (k, v) in beside.json { o[k] = v }
            return o
        }
    }

    /// How to take back one applied action.
    public struct UndoRecord: Equatable, Sendable {
        /// `u<n>`.
        public var id: String
        public var atMs: Int64
        public var untilMs: Int64
        public var summary: String
        /// Field name to `{add, drop}` or `{was, now}`, as stored.
        public var changes: JSONObject
        public var meal: MealUndo?
        public var logged: EventChange
        public var took: [String]

        static func read(_ v: JSONValue) -> UndoRecord? {
            let m = CoachRead.map(v)
            guard let id = matches(m["id"], /u[0-9]{1,6}/), let at = CoachRead.instant(m["at"]),
                let until = CoachRead.instant(m["until"]), let summary = CoachRead.text(m["summary"], 160)
            else { return nil }
            let meal = MealUndo.read(m["meal"])
            if given(m["meal"]) && meal == nil { return nil }
            let logged = EventChange.read(CoachRead.map(m["logged"]))
            let took = CoachRead.listOf(m["took"], max: 12) { CoachRead.text($0, 128) }
            guard let changes = m["changes"]?.object,
                !(changes.isEmpty && meal == nil && logged.isEmpty && took.isEmpty)
            else { return nil }
            return UndoRecord(
                id: id, atMs: at, untilMs: until, summary: summary, changes: changes, meal: meal, logged: logged,
                took: took)
        }

        var json: JSONObject {
            var o = JSONObject()
            o["id"] = .string(id)
            o["at"] = .int(atMs)
            o["until"] = .int(untilMs)
            o["summary"] = .string(summary)
            o["changes"] = .object(changes)
            if let meal { o["meal"] = .object(meal.json) }
            if !logged.isEmpty { o["logged"] = .object(logged.json) }
            if !took.isEmpty { o["took"] = .array(took.map(JSONValue.string)) }
            return o
        }
    }

    // MARK: Block

    public struct BlockPhase: Equatable, Sendable {
        public var weeks: Int64
        public var name: String
        public var focus: String

        static func read(_ v: JSONValue) -> BlockPhase? {
            let m = CoachRead.map(v)
            guard let weeks = CoachRead.int(m["weeks"], 1, 12), let name = CoachRead.text(m["name"], 40),
                let focus = CoachRead.text(m["focus"], 200)
            else { return nil }
            return BlockPhase(weeks: weeks, name: name, focus: focus)
        }

        var json: JSONObject { JSONObject(["weeks": .int(weeks), "name": .string(name), "focus": .string(focus)]) }
    }

    public struct Retest: Equatable, Sendable {
        /// `t<n>`; empty before the device numbers it.
        public var id: String
        public var day: String
        public var title: String
        public var measure: RetestMeasure

        static func read(_ v: JSONValue) -> Retest? {
            let m = CoachRead.map(v)
            let id = matches(m["id"], /t[0-9]{1,6}/)
            guard let day = CoachRead.day(m["day"]), let title = CoachRead.text(m["title"], 40),
                let measure: RetestMeasure = CoachRead.named(m["measure"]), !given(m["id"]) || id != nil
            else { return nil }
            return Retest(id: id ?? "", day: day, title: title, measure: measure)
        }

        var json: JSONObject {
            var o = JSONObject()
            if !id.isEmpty { o["id"] = .string(id) }
            o["day"] = .string(day)
            o["title"] = .string(title)
            o["measure"] = .string(measure.rawValue)
            return o
        }
    }

    /// The coach's 8 to 12 week outline of phases and dated re-tests.
    public struct TrainingBlock: Equatable, Sendable {
        public var start: String
        public var weeks: Int64
        public var goal: String
        public var phases: [BlockPhase]
        public var retests: [Retest]
        public var setAtMs: Int64

        static func read(_ v: JSONValue?) -> TrainingBlock? {
            let m = CoachRead.map(v)
            guard let start = CoachRead.day(m["start"]), let weeks = CoachRead.int(m["weeks"], 8, 12),
                let goal = CoachRead.text(m["goal"], 200), let setAt = CoachRead.instant(m["setAt"])
            else { return nil }
            return TrainingBlock(
                start: start, weeks: weeks, goal: goal, phases: CoachRead.listOf(m["phases"], max: 6, BlockPhase.read),
                retests: CoachRead.listOf(m["retests"], max: 8, Retest.read), setAtMs: setAt)
        }

        var json: JSONObject {
            var o = JSONObject()
            o["start"] = .string(start)
            o["weeks"] = .int(weeks)
            o["goal"] = .string(goal)
            o["phases"] = .array(phases.map { .object($0.json) })
            o["retests"] = .array(retests.map { .object($0.json) })
            o["setAt"] = .int(setAtMs)
            return o
        }
    }

    // MARK: Foods

    public enum FoodUnit: String, Sendable { case g, ml }
    public enum FoodSource: String, Sendable { case label, estimate }

    /// `HabitAmount`: one habit and how much of it.
    public struct HabitAmount: Equatable, Sendable {
        public var habit: String
        public var amount: Double

        public init(habit: String, amount: Double) {
            self.habit = habit
            self.amount = amount
        }

        static func read(_ v: JSONValue) -> HabitAmount? {
            let m = CoachRead.map(v)
            guard let habit = CoachRead.text(m["habit"], 128), let amount = countIn(m["amount"]) else { return nil }
            return HabitAmount(habit: habit, amount: amount)
        }

        var json: JSONObject { JSONObject(["habit": .string(habit), "amount": numberOut(amount)]) }
    }

    /// `FoodCounts`: `size` of a food in its unit is each habit by its amount; at most 4 habits, each once.
    public struct FoodCounts: Equatable, Sendable {
        public var size: Double
        public var habits: [HabitAmount]

        public init(size: Double, habits: [HabitAmount]) {
            self.size = size
            self.habits = habits
        }

        static func read(_ v: JSONValue?) -> FoodCounts? {
            let m = CoachRead.map(v)
            guard let size = m["size"]?.number, size.isFinite, size > 0, m["habits"]?.array != nil else { return nil }
            var seen = Set<String>()
            var habits = [HabitAmount]()
            for h in CoachRead.listOf(m["habits"], HabitAmount.read) where seen.count < 4 && seen.insert(h.habit).inserted {
                habits.append(h)
            }
            return FoodCounts(size: size, habits: habits)
        }

        var json: JSONObject {
            JSONObject(["size": numberOut(size), "habits": .array(habits.map { .object($0.json) })])
        }
    }

    public struct BatchItem: Equatable, Sendable {
        public var name: String
        public var amount: Double
        public var unit: AmountUnit

        static func read(_ v: JSONValue) -> BatchItem? {
            let m = CoachRead.map(v)
            guard let name = CoachRead.text(m["name"], 60), let amount = kitchenAmount(m["amount"], max: 5000),
                let unit: AmountUnit = CoachRead.named(m["unit"])
            else { return nil }
            return BatchItem(name: name, amount: amount, unit: unit)
        }

        var json: JSONObject { JSONObject(["name": .string(name), "amount": numberOut(amount), "unit": .string(unit.rawValue)]) }
    }

    /// A cooked batch: what went in and what it made, by weight or portions or both.
    public struct FoodBatch: Equatable, Sendable {
        public var items: [BatchItem]
        public var madeG: Double?
        public var servings: Int64?

        static func read(_ v: JSONValue?) -> FoodBatch? {
            guard let m = v?.object else { return nil }
            let madeG = kitchenAmount(m["madeG"], max: 5000), servings = CoachRead.int(m["servings"], 1, 40)
            if madeG == nil && servings == nil { return nil }
            return FoodBatch(items: CoachRead.listOf(m["items"], max: 30, BatchItem.read), madeG: madeG, servings: servings)
        }

        var json: JSONObject {
            var o = JSONObject(["items": .array(items.map { .object($0.json) })])
            if let madeG { o["madeG"] = numberOut(madeG) }
            if let servings { o["servings"] = .int(servings) }
            return o
        }
    }

    /// A food the coach read off a label or estimated.
    public struct Food: Equatable, Sendable {
        public var name: String
        public var brand: String?
        public var unit: FoodUnit
        /// For 100 of `unit`.
        public var per100: Nutrients
        public var serving: Double?
        public var pack: Double?
        public var source: FoodSource
        public var atMs: Int64
        /// The album id of the photo its figures came from.
        public var photo: String?
        public var counts: FoodCounts?
        public var batch: FoodBatch?

        /// food.dart `weightless`: a batch saved by its portions alone. `per100` holds one serving, its `serving` is
        /// 100 and its `pack` 100 a serving, and no weight of it is known, so it takes no g.
        public var weightless: Bool { batch != nil && batch?.madeG == nil }

        /// food.dart `amountOf`: `amount` of `unit` in the food's own unit; nil when the food has no such size, or is
        /// measured the other way.
        public func amountOf(_ amount: Double, _ as: AmountUnit) -> Double? {
            switch `as` {
            case .g: self.unit == .g && !weightless ? amount : nil
            case .ml: self.unit == .ml && !weightless ? amount : nil
            case .serving: serving.map { amount * $0 }
            case .pack: pack.map { amount * $0 }
            }
        }

        /// food.dart `nutrientsFor`: what `amount` of `unit` holds; nil as `amountOf`.
        public func nutrientsFor(_ amount: Double, _ as: AmountUnit) -> Nutrients? {
            amountOf(amount, `as`).map { per100.scaled($0 / 100) }
        }

        static func read(_ v: JSONValue) -> Food? {
            let m = CoachRead.map(v)
            guard let name = CoachRead.text(m["name"], 60), let unit: FoodUnit = CoachRead.named(m["unit"]),
                let at = CoachRead.instant(m["at"])
            else { return nil }
            return Food(
                name: name, brand: CoachRead.text(m["brand"], 40), unit: unit, per100: Nutrients.read(m["per100"]),
                serving: kitchenAmount(m["serving"], max: 5000), pack: kitchenAmount(m["pack"], max: 5000),
                source: CoachRead.named(m["source"]) ?? .estimate, atMs: at, photo: matches(m["photo"], /f[0-9]{1,6}/),
                counts: FoodCounts.read(m["counts"]), batch: FoodBatch.read(m["batch"]))
        }

        var json: JSONObject {
            var o = JSONObject()
            o["name"] = .string(name)
            if let brand { o["brand"] = .string(brand) }
            o["unit"] = .string(unit.rawValue)
            o["per100"] = .object(per100.json)
            if let serving { o["serving"] = numberOut(serving) }
            if let pack { o["pack"] = numberOut(pack) }
            o["source"] = .string(source.rawValue)
            o["at"] = .int(atMs)
            if let photo { o["photo"] = .string(photo) }
            if let counts { o["counts"] = .object(counts.json) }
            if let batch { o["batch"] = .object(batch.json) }
            return o
        }
    }

    /// What goes with one of a habit when nobody says: `amount` of the food called `food`.
    public struct Usual: Equatable, Sendable {
        public var food: String
        public var amount: Double
        public var unit: AmountUnit
        /// When it was set: an entry made before has none.
        public var atMs: Int64

        public init(food: String, amount: Double, unit: AmountUnit, atMs: Int64) {
            self.food = food
            self.amount = amount
            self.unit = unit
            self.atMs = atMs
        }

        static func read(_ v: JSONValue) -> Usual? {
            let m = CoachRead.map(v)
            guard let food = CoachRead.text(m["food"], 60), let amount = kitchenAmount(m["amount"], max: 5000),
                let unit: AmountUnit = CoachRead.named(m["unit"]), let at = CoachRead.instant(m["at"])
            else { return nil }
            return Usual(food: food, amount: amount, unit: unit, atMs: at)
        }

        var json: JSONObject {
            JSONObject(["food": .string(food), "amount": numberOut(amount), "unit": .string(unit.rawValue), "at": .int(atMs)])
        }
    }

    public struct HabitUsual: Equatable, Sendable {
        /// The habit's document id.
        public var habit: String
        public var usual: Usual

        public init(habit: String, usual: Usual) {
            self.habit = habit
            self.usual = usual
        }
    }
}

/// Whether `needle` occurs in `hay`, scalar by scalar (Dart's RegExp matches code units, never graphemes).
private func scalarsContain(_ hay: String, _ needle: String) -> Bool {
    let h = Array(hay.unicodeScalars), n = Array(needle.unicodeScalars)
    guard h.count >= n.count else { return false }
    return (0...(h.count - n.count)).contains { Array(h[$0..<($0 + n.count)]) == n }
}
