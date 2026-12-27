import Foundation
import Store

extension ActionArea {
    /// The coach's are `child.draft` (non-clinical fields only), `child.offMeals` and `child.remove`. Allergies, the
    /// ladder step, the dairy cut and who set them are set only on the child's page, by actions with no coach entry.
    static var children: ActionArea {
        ActionArea(
            actions: [ChildDraft.self, ChildSave.self, ChildSetLadder.self, ChildOffMeals.self, ChildRemove.self],
            what: [
                (ChildDraft.id, "A child's details"), (ChildSave.id, "A child's details"),
                (ChildSetLadder.id, "A child's milk-ladder step"), (ChildOffMeals.id, "Taking a child off planned meals"),
                (ChildRemove.id, "Removing a child"),
            ])
    }
}

enum ChildRules {
    static let name = Schema.string(minUTF16: 1, maxUTF16: DependentBounds.name, refusal: .name)
    static let day = Schema.string(pattern: Schema.dayPattern, refusal: .day)
    static let texture = Schema.string(values: ["smooth", "mashed", "soft", "family"])
    static let dislikes = Schema.string(maxUTF16: DependentBounds.dislikes, refusal: .long)
    static let notes = Schema.string(maxUTF16: DependentBounds.notes, refusal: .long)
    static let snacks = Schema.integer(minimum: 0, maximum: DependentBounds.maxSnacks)
    static let allergy = Schema.object(
        properties: [
            ("name", .string(minUTF16: 1, maxUTF16: DependentBounds.allergyName, refusal: .name)),
            ("kind", .string(values: ["ige", "non_ige", "unknown"])),
            (
                "aliases",
                .array(items: .string(minUTF16: 1, maxUTF16: DependentBounds.allergyName, refusal: .long), maxItems: DependentBounds.aliases)
            ),
        ], required: ["name", "kind"])
    static let mainMilk = Schema.object(
        properties: [
            ("kind", .string(values: ["breast", "formula", "plant", "cows", "none", "unset"])),
            ("formula", .string(maxUTF16: DependentBounds.formula, refusal: .long)),
            ("plant", .string(values: ["oat", "soya", "pea", "coconut", "almond", "hemp", "other"])),
            ("ml", .integer(minimum: 0, maximum: DependentBounds.maxMl, refusal: .amount)),
        ], required: ["kind"])

    static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .name: "Give a name of 1 to 40 characters."
        case .day: "That birthday can't be saved. Pick a day up to today."
        case .bounds: "Penchant plans for four children at most."
        case .clinical: "Allergies and the milk ladder are set on the child's page, by you."
        default: RecordRules.words(code, thing: "child")
        }
    }

    static func ms(_ ctx: ActionContext) -> Int64 { RecordRules.ms(ctx.now) }

    static func doc(_ id: String, in journal: Journal) async throws -> ShelfDoc? {
        try await journal.foodShelves().doc(.dependents, id: id)
    }

    /// Writes `body` over `doc` (or creates it), refusing a body the frozen reader would drop.
    static func put(_ body: JSONObject, id: String, over doc: ShelfDoc?, journal: Journal, action: ActionID, ctx: ActionContext)
        async throws -> Change
    {
        guard Dependent.read(.object(body)) != nil else { throw WriteRefusal.badShape }
        try await reaching {
            try await journal.foodShelves().apply(
                [.put(.dependents, id: id, body: body, basedOn: doc?.rev, createdAtMs: doc?.createdAtMs ?? ms(ctx))],
                action: action.rawValue)
        }
        return back(.dependents, id: id, doc: doc, left: body, ctx: ctx)
    }

    /// A shelf change that Undo puts back as `doc` was.
    static func back(_ shelf: FoodShelf, id: String, doc: ShelfDoc?, left: JSONObject?, ctx: ActionContext) -> Change {
        let row = ShelfUndo.Row.restore(shelf, id: id, was: doc?.body, createdAtMs: doc?.createdAtMs ?? ms(ctx), left: left)
        return Change(writes: [], refs: [], undo: [.restoreShelves(ShelfUndo(rows: [row]))])
    }

    static func name(_ id: String, in journal: Journal) async throws -> String? {
        try await doc(id, in: journal).flatMap { Dependent.read(.object($0.body))?.name }
    }

    /// A household's write offline is refused as `notReached`, so the page can tell it from any other failure.
    static func reaching(_ write: () async throws -> Void) async throws {
        do {
            try await write()
        } catch ShelfError.notReached {
            throw PlanRefusal(code: .notReached)
        }
    }

    /// Sets or clears one text key, leaving every other key where it was; an empty text clears it.
    static func set(_ o: inout JSONObject, _ key: String, _ text: String?) {
        guard let text else { return }
        let t = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        o[key] = t.isEmpty ? nil : .string(t)
    }

    /// A new child's required keys, in `Dependent.toJson`'s order.
    static func fresh(ctx: ActionContext) -> JSONObject {
        JSONObject(["v": .int(1), "name": .string(""), "born": .string(""), "eats": .bool(true), "nameToCoach": .bool(false)])
    }

    /// The page's own tap only: the runner's tool path does not yet refuse a UI-only action, so these do.
    static func fromPage(_ ctx: ActionContext) -> Bool { ctx.via != .coach && ctx.via != .spoken }

    static func born(_ day: String, ctx: ActionContext) -> Bool {
        DayKey(parsing: day).map { $0 <= ctx.today } ?? false
    }
}

/// The non-clinical fields a parent edits and the coach may draft.
public struct ChildDetails: Codable, Sendable, Equatable {
    public var name: String?
    public var born: String?
    public var texture: String?
    public var dislikes: String?
    public var notes: String?
    public var snacks: Int64?
    public var eats: Bool?

    public init(
        name: String? = nil, born: String? = nil, texture: String? = nil, dislikes: String? = nil, notes: String? = nil,
        snacks: Int64? = nil, eats: Bool? = nil
    ) {
        self.name = name
        self.born = born
        self.texture = texture
        self.dislikes = dislikes
        self.notes = notes
        self.snacks = snacks
        self.eats = eats
    }

    static let properties: [(String, Schema)] = [
        ("name", ChildRules.name), ("born", ChildRules.day), ("texture", ChildRules.texture),
        ("dislikes", ChildRules.dislikes), ("notes", ChildRules.notes), ("snacks", ChildRules.snacks), ("eats", .boolean),
    ]

    func patch(_ o: inout JSONObject) {
        ChildRules.set(&o, "name", name)
        if let born { o["born"] = .string(born) }
        if let texture { o["texture"] = .string(texture) }
        ChildRules.set(&o, "dislikes", dislikes)
        ChildRules.set(&o, "notes", notes)
        if let snacks { o["snacks"] = .int(snacks) }
        if let eats { o["eats"] = .bool(eats) }
    }
}

/// `child.draft`: the coach adding a child or changing what they eat, never what keeps them safe. Its schema
/// holds no clinical key, so a draft carrying allergies or a ladder step is refused whole.
public enum ChildDraft: Action {
    public struct Input: Codable, Sendable, Equatable {
        /// Nil adds a child, which then needs `name` and `born`.
        public var childId: String?
        public var name: String?
        public var born: String?
        public var texture: String?
        public var dislikes: String?
        public var notes: String?
        public var snacks: Int64?
        public var eats: Bool?

        public init(childId: String? = nil, _ d: ChildDetails) {
            self.childId = childId
            name = d.name
            born = d.born
            texture = d.texture
            dislikes = d.dislikes
            notes = d.notes
            snacks = d.snacks
            eats = d.eats
        }

        var details: ChildDetails {
            ChildDetails(name: name, born: born, texture: texture, dislikes: dislikes, notes: notes, snacks: snacks, eats: eats)
        }
    }

    public static let id = ActionID("child.draft")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("children"), .coach]
    public static let schema = Schema.object(
        properties: [("childId", RecordRules.id)] + ChildDetails.properties, required: [], refusal: .clinical)
    public static let codes: [RefusalCode] = [.shape, .clinical, .name, .day, .long, .gone, .bounds]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        try await ChildSave.checkDetails(childId: i.childId, i.details, in: journal, ctx: ctx)
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        try await ChildSave.write(childId: i.childId, i.details, clinical: nil, in: journal, ctx: ctx, action: id)
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        var said: [String] = []
        if i.childId != nil, let name = i.name { said.append("now \(name)") }
        if let born = i.born.flatMap({ DayKey(parsing: $0) }) { said.append("born \(Wording.day(born, ctx: ctx))") }
        if let texture = i.texture { said.append("\(texture) food") }
        if let dislikes = i.dislikes { said.append(dislikes.isEmpty ? "dislikes nothing" : "dislikes \(dislikes)") }
        if let snacks = i.snacks { said.append(snacks == 1 ? "1 snack a day" : "\(snacks) snacks a day") }
        if let eats = i.eats { said.append(eats ? "eats with you" : "not eating with you") }
        if let notes = i.notes { said.append(notes) }
        var who = i.name ?? "A child"
        if let id = i.childId { who = try await ChildRules.name(id, in: journal) ?? "A child" }
        return said.isEmpty ? who : "\(who) · \(said.joined(separator: ", "))"
    }

    public static func words(_ code: RefusalCode) -> String? { ChildRules.words(code) }
}

/// What only the parent sets, on the child's page: allergies, may-contain labels, soya, baked milk, the labels they
/// checked (the one way past `child_unverified`), their main milk, supplements and whether the coach hears the child's
/// name.
public struct ChildClinical: Codable, Sendable, Equatable {
    public struct Allergy: Codable, Sendable, Equatable {
        public var name: String
        public var kind: String
        /// Other words for it to watch for; nil keeps those stored.
        public var aliases: [String]?
        public init(name: String, kind: String, aliases: [String]? = nil) {
            self.name = name
            self.kind = kind
            self.aliases = aliases
        }
    }

    public struct Milk: Codable, Sendable, Equatable {
        /// A `MilkKind`, or "unset".
        public var kind: String
        public var formula: String?
        public var plant: String?
        /// About how much a day.
        public var ml: Int64?
        public init(kind: String, formula: String? = nil, plant: String? = nil, ml: Int64? = nil) {
            self.kind = kind
            self.formula = formula
            self.plant = plant
            self.ml = ml
        }
    }

    public var allergies: [Allergy]?
    public var mayContain: String?
    /// "yes", "no" or "unset".
    public var soya: String?
    public var bakedMilk: String?
    public var checked: [String]?
    public var nameToCoach: Bool?
    public var mainMilk: Milk?
    public var supplements: [String]?

    public init(
        allergies: [Allergy]? = nil, mayContain: String? = nil, soya: String? = nil, bakedMilk: String? = nil,
        checked: [String]? = nil, nameToCoach: Bool? = nil, mainMilk: Milk? = nil, supplements: [String]? = nil
    ) {
        self.mainMilk = mainMilk
        self.supplements = supplements
        self.allergies = allergies
        self.mayContain = mayContain
        self.soya = soya
        self.bakedMilk = bakedMilk
        self.checked = checked
        self.nameToCoach = nameToCoach
    }

    static let tri = Schema.string(values: ["yes", "no", "unset"])
    static let properties: [(String, Schema)] = [
        ("allergies", .array(items: ChildRules.allergy, maxItems: DependentBounds.allergies)),
        ("mayContain", .string(values: ["avoid", "allow", "ask"])), ("soya", tri), ("bakedMilk", tri),
        (
            "checked",
            .array(items: .string(minUTF16: 1, maxUTF16: DependentBounds.checkedName, refusal: .long), maxItems: DependentBounds.checked)
        ),
        ("nameToCoach", .boolean), ("mainMilk", ChildRules.mainMilk),
        (
            "supplements",
            .array(items: .string(minUTF16: 1, maxUTF16: DependentBounds.supplement, refusal: .long), maxItems: DependentBounds.supplements)
        ),
    ]

    private static func texts(_ list: [String]) -> JSONValue? {
        let kept = list.map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }.filter { !$0.isEmpty }
        return kept.isEmpty ? nil : .array(kept.map(JSONValue.string))
    }

    func patch(_ o: inout JSONObject) {
        if let supplements { o["supplements"] = Self.texts(supplements) }
        if let mainMilk {
            var m = o["mainMilk"]?.object ?? JSONObject()
            m["kind"] = .string(mainMilk.kind)
            m["formula"] = mainMilk.formula.flatMap { Self.texts([$0])?.array?.first }
            m["plant"] = mainMilk.plant.map(JSONValue.string)
            m["ml"] = mainMilk.ml.map(JSONValue.int)
            o["mainMilk"] = mainMilk.kind == "unset" ? nil : .object(m)
        }
        if let allergies {
            // An allergy the parent kept keeps its aliases and any key this build does not know.
            let old = o["allergies"]?.array ?? []
            let list: [JSONValue] = allergies.map { a in
                let name = a.name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
                var entry = old.compactMap(\.object).first { $0["name"]?.string?.lowercased() == name.lowercased() } ?? JSONObject()
                entry["name"] = .string(name)
                entry["kind"] = .string(a.kind)
                if let aliases = a.aliases { entry["aliases"] = Self.texts(aliases) }
                return .object(entry)
            }
            o["allergies"] = list.isEmpty ? nil : .array(list)
        }
        if let mayContain { o["mayContain"] = .string(mayContain) }
        if let checked { o["checked"] = Self.texts(checked) }
        if let nameToCoach { o["nameToCoach"] = .bool(nameToCoach) }
        func tri(_ key: String, _ v: String?) {
            switch v {
            case "yes": o[key] = .bool(true)
            case "no": o[key] = .bool(false)
            case "unset": o[key] = nil
            default: break
            }
        }
        let bakedWasFalse = o["bakedMilk"] == .bool(false)
        tri("soya", soya)
        tri("bakedMilk", bakedMilk)
        // A step that stopped acting for "no baked milk" needs a fresh confirm before it acts again.
        if bakedWasFalse, o["bakedMilk"] != .bool(false), var ladder = o["ladder"]?.object {
            ladder["confirmedAt"] = nil
            o["ladder"] = .object(ladder)
        }
    }
}

/// `child.save`: the child's page, by the parent. Adds a child (four at most) or changes one, clinical fields
/// included; there is no coach entry.
public enum ChildSave: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var childId: String?
        public var details: ChildDetails
        public var clinical: ChildClinical?

        public init(childId: String? = nil, details: ChildDetails, clinical: ChildClinical? = nil) {
            self.childId = childId
            self.details = details
            self.clinical = clinical
        }
    }

    public static let id = ActionID("child.save")
    public static let policy = ApplyPolicy.uiOnly
    public static let entryPoints: [EntryPoint] = [.route("children")]
    public static let schema = Schema.object(
        properties: [
            ("childId", RecordRules.id), ("details", .object(properties: ChildDetails.properties, required: [])),
            ("clinical", .object(properties: ChildClinical.properties, required: [])),
        ], required: ["details"])
    public static let codes: [RefusalCode] = [.shape, .name, .day, .long, .gone, .bounds, .amount]

    static func checkDetails(childId: String?, _ d: ChildDetails, in journal: Journal, ctx: ActionContext) async throws
        -> [RefusalCode]
    {
        if let born = d.born, !ChildRules.born(born, ctx: ctx) { return [.day] }
        if let childId {
            return try await ChildRules.doc(childId, in: journal) == nil ? [.gone] : []
        }
        guard d.name.map({ !$0.trimmingCharacters(in: .whitespaces).isEmpty }) == true, d.born != nil else { return [.shape] }
        let count = try await journal.foodShelves().read(.dependents).count
        return count >= DependentBounds.children ? [.bounds] : []
    }

    static func write(
        childId: String?, _ d: ChildDetails, clinical: ChildClinical?, in journal: Journal, ctx: ActionContext, action: ActionID
    ) async throws -> Change {
        var doc: ShelfDoc?
        if let childId { doc = try await ChildRules.doc(childId, in: journal) }
        var body = doc?.body ?? ChildRules.fresh(ctx: ctx)
        d.patch(&body)
        clinical?.patch(&body)
        body["at"] = .int(ChildRules.ms(ctx))
        return try await ChildRules.put(body, id: childId ?? ctx.newID(), over: doc, journal: journal, action: action, ctx: ctx)
    }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        guard ChildRules.fromPage(ctx) else { return [.shape] }
        return try await checkDetails(childId: i.childId, i.details, in: journal, ctx: ctx)
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        try await write(childId: i.childId, i.details, clinical: i.clinical, in: journal, ctx: ctx, action: id)
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        i.childId == nil ? "Added \(i.details.name ?? "a child")." : "Saved."
    }

    public static func words(_ code: RefusalCode) -> String? { ChildRules.words(code) }
}

/// `child.setLadder`: the milk-ladder step, by the parent on a clinician's say-so. Step 0 takes the child off the
/// ladder. A lower step saves at once and keeps the chart it was confirmed on. Any other write that names a chart
/// is the raise confirm and needs `confirm` equal to the step; one that names none clears the chart and the
/// confirm, so it cannot act. Nothing else makes a stored step act. `lowerOnly` writes nothing unless the step is
/// still above `step` when the write is made: a lowering held offline, saved later, never raises a step the other
/// phone lowered further meanwhile.
public enum ChildSetLadder: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var childId: String
        public var step: Int64
        public var by: String?
        public var chart: Chart?
        /// The step the parent confirmed on the confirm page.
        public var confirm: Int64?
        public var lowerOnly: Bool?

        public struct Chart: Codable, Sendable, Equatable {
            public var id: String
            public var version: Int64
            public init(id: String, version: Int64) {
                self.id = id
                self.version = version
            }
        }

        public init(
            childId: String, step: Int64, by: LadderBy? = nil, chart: Chart? = nil, confirm: Int64? = nil, lowerOnly: Bool? = nil
        ) {
            self.childId = childId
            self.step = step
            self.by = by?.rawValue
            self.chart = chart
            self.confirm = confirm
            self.lowerOnly = lowerOnly
        }
    }

    public static let id = ActionID("child.setLadder")
    public static let policy = ApplyPolicy.uiOnly
    public static let entryPoints: [EntryPoint] = [.route("children"), .need("ladderConfirm")]
    public static let schema = Schema.object(
        properties: [
            ("childId", RecordRules.id), ("step", .integer(minimum: 0, maximum: DependentBounds.maxLadderStep)),
            ("by", .string(values: ["dietitian", "doctor", "parent"])),
            (
                "chart",
                .object(properties: [("id", .string(minUTF16: 1, maxUTF16: 40)), ("version", .integer(minimum: 1))], required: ["id", "version"])
            ),
            ("confirm", .integer(minimum: 1, maximum: DependentBounds.maxLadderStep)), ("lowerOnly", .boolean),
        ], required: ["childId", "step"])
    public static let codes: [RefusalCode] = [.shape, .gone, .bounds, .notReached]

    /// Whether this write lowers the stored step (or takes the child off the ladder).
    static func lowers(_ i: Input, from old: LadderStep?) -> Bool { i.step == 0 || i.step < (old?.step ?? 0) }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        guard ChildRules.fromPage(ctx) else { return [.shape] }
        guard let doc = try await ChildRules.doc(i.childId, in: journal), let child = Dependent.read(.object(doc.body))
        else { return [.gone] }
        if !lowers(i, from: child.ladder), i.chart != nil, i.confirm != i.step { return [.bounds] }
        return []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        guard let doc = try await ChildRules.doc(i.childId, in: journal), let child = Dependent.read(.object(doc.body))
        else { throw UndoGone() }
        if i.lowerOnly == true, !lowers(i, from: child.ladder) { return Change(writes: [], refs: [], undo: nil) }
        var body = doc.body
        if i.step == 0 {
            body["ladder"] = nil
        } else {
            var ladder = body["ladder"]?.object ?? JSONObject()
            ladder["step"] = .int(i.step)
            ladder["at"] = .string(ctx.today.text)
            if let by = i.by { ladder["by"] = .string(by) }
            if !lowers(i, from: child.ladder) {
                if let chart = i.chart {
                    ladder["chart"] = .object(LadderChartRef(id: chart.id, version: chart.version).json)
                    ladder["confirmedAt"] = .string(ctx.today.text)
                } else {
                    ladder["chart"] = nil
                    ladder["confirmedAt"] = nil
                }
            }
            body["ladder"] = .object(ladder)
        }
        body["at"] = .int(ChildRules.ms(ctx))
        return try await ChildRules.put(body, id: i.childId, over: doc, journal: journal, action: id, ctx: ctx)
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        i.step == 0 ? "Off the milk ladder." : "Milk ladder: step \(i.step)."
    }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .bounds: "Confirm the step on its page first."
        case .notReached: "A household's change needs a connection."
        default: RecordRules.words(code, thing: "child")
        }
    }
}

/// `child.offMeals`: after a lowering, takes the child off the planned meals they may no longer have: a plain write
/// for a person alone, one transaction in a household. The grown-ups keep the meal; a meal only the child ate
/// leaves the plan, and so does a day left with none. The plan's `at` is kept, so the shopping ticks still hold.
public enum ChildOffMeals: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var childId: String
        public var planId: String
        /// `PlannedMealRef.id`s.
        public var meals: [String]

        public init(childId: String, planId: String, meals: [String]) {
            self.childId = childId
            self.planId = planId
            self.meals = meals
        }
    }

    public static let id = ActionID("child.offMeals")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("children"), .coach]
    public static let schema = Schema.object(
        properties: [("childId", RecordRules.id), ("planId", RecordRules.id), ("meals", .array(items: RecordRules.id, maxItems: 60))],
        required: ["childId", "planId", "meals"])
    public static let codes: [RefusalCode] = [.shape, .gone, .changed, .notReached]

    /// The plan body with the child off `meals`; nil when that would leave the plan with no day. A lowering held
    /// offline shows the plans through this on the phone that made it.
    public static func rewrite(_ body: JSONObject, childID: String, meals: Set<String>) -> JSONObject? {
        guard let week = body["weekStart"]?.string, let days = body["days"]?.array else { return nil }
        var out = body
        var kept: [JSONValue] = []
        for dayValue in days {
            guard var day = dayValue.object, let date = day["day"]?.string, let list = day["meals"]?.array else {
                kept.append(dayValue)
                continue
            }
            var left: [JSONValue] = []
            for mealValue in list {
                guard var meal = mealValue.object, let name = meal["name"]?.string,
                    let slot = meal["slot"]?.string.flatMap(MealSlot.init(rawValue:)),
                    meals.contains(PlannedMealRef(week: week, day: date, slot: slot, name: name).id),
                    var children = meal["children"]?.object, children[childID] != nil
                else {
                    left.append(mealValue)
                    continue
                }
                children[childID] = nil
                if children.isEmpty {
                    if meal["childOnly"] == .bool(true) { continue }
                    meal["children"] = nil
                } else {
                    meal["children"] = .object(children)
                }
                left.append(.object(meal))
            }
            guard !left.isEmpty else { continue }
            day["meals"] = .array(left)
            kept.append(.object(day))
        }
        guard !kept.isEmpty else { return nil }
        out["days"] = .array(kept)
        return out
    }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        return try await journal.foodShelves().doc(.mealPlans, id: i.planId) == nil ? [.gone] : []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        let shelves = try await journal.foodShelves()
        guard let doc = try await shelves.doc(.mealPlans, id: i.planId) else { throw UndoGone() }
        guard let body = rewrite(doc.body, childID: i.childId, meals: Set(i.meals)), MealPlan.read(.object(body)) != nil
        else { throw PlanRefusal(code: .changed) }
        try await ChildRules.reaching {
            try await shelves.apply(
                [.put(.mealPlans, id: i.planId, body: body, basedOn: doc.rev, createdAtMs: doc.createdAtMs ?? ChildRules.ms(ctx))],
                action: id.rawValue)
        }
        return ChildRules.back(.mealPlans, id: i.planId, doc: doc, left: body, ctx: ctx)
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        let plan = try await journal.foodShelves().doc(.mealPlans, id: i.planId).flatMap { MealPlan.read(.object($0.body)) }
        let off = plan.map { PlannedMealRef.all(in: $0).map(\.ref).filter { i.meals.contains($0.id) }.map(\.name) } ?? []
        let who = try await ChildRules.name(i.childId, in: journal) ?? "Your child"
        return "\(who) · off \(off.isEmpty ? "\(i.meals.count) meals" : off.joined(separator: ", "))"
    }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .changed: "That would leave the plan empty. Change those meals on the plan instead."
        case .notReached: "The shared plan needs a connection to change."
        default: RecordRules.words(code, thing: "plan")
        }
    }
}

/// `child.remove`: the parent removes a child.
public enum ChildRemove: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var childId: String
        public init(childId: String) { self.childId = childId }
    }

    public static let id = ActionID("child.remove")
    public static let policy = ApplyPolicy.confirm(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("children"), .coach]
    public static let schema = Schema.object(properties: [("childId", RecordRules.id)], required: ["childId"])
    public static let codes: [RefusalCode] = [.shape, .gone, .notReached]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        return try await ChildRules.doc(i.childId, in: journal) == nil ? [.gone] : []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        guard let doc = try await ChildRules.doc(i.childId, in: journal) else { throw UndoGone() }
        try await ChildRules.reaching {
            try await journal.foodShelves().apply([.delete(.dependents, id: i.childId, basedOn: doc.rev)], action: id.rawValue)
        }
        return ChildRules.back(.dependents, id: i.childId, doc: doc, left: nil, ctx: ctx)
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        "Removed \(try await ChildRules.name(i.childId, in: journal) ?? "the child")."
    }

    public static func words(_ code: RefusalCode) -> String? {
        code == .notReached ? "A household's change needs a connection." : RecordRules.words(code, thing: "child")
    }
}
