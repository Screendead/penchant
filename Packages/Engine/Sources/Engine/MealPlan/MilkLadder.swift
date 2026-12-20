import Foundation
import Store

/// How much milk a food holds, from a fixed source: `free`, or one of the ladder table's forms by its id.
public enum MilkForm: Hashable, Sendable {
    case free
    case form(String)

    public init?(_ stored: String?) {
        guard let stored, !stored.isEmpty else { return nil }
        self = stored == "free" ? .free : .form(stored)
    }

    public var stored: String { if case .form(let id) = self { id } else { "free" } }
}

/// One chart a clinician may hand out, as `ladder-charts.json` holds it. Each step lists its whole allowed set, the
/// lower steps' forms included, so nothing is inherited at check time.
public struct LadderChart: Equatable, Sendable {
    public struct Step: Equatable, Sendable {
        public var name: String
        public var forms: [String]
        public var examples: [String]

        public init(name: String, forms: [String], examples: [String]) {
            self.name = name
            self.forms = forms
            self.examples = examples
        }
    }

    public var id: String
    public var version: Int
    public var source: String
    /// A person has checked every step against the published chart. Until then the steps show and never act.
    public var checked: Bool
    /// Step 1 first.
    public var steps: [Step]

    public init(id: String, version: Int, source: String, checked: Bool = false, steps: [Step]) {
        self.id = id
        self.version = version
        self.source = source
        self.checked = checked
        self.steps = steps
    }
}

/// The ladder table shared with `functions/`. Content copied from the published chart it names and reviewed by a
/// person; never written by a model. An empty table makes every step act as 0.
public struct LadderTable: Equatable, Sendable {
    public var charts: [LadderChart]

    public init(charts: [LadderChart]) { self.charts = charts }

    public static let empty = LadderTable(charts: [])

    public static func read(_ v: JSONValue) -> LadderTable? {
        guard let list = v.object?["charts"]?.array else { return nil }
        return LadderTable(
            charts: list.compactMap { c in
                guard let o = c.object, let id = o["id"]?.string, let version = o["version"]?.int, let steps = o["steps"]?.array
                else { return nil }
                return LadderChart(
                    id: id, version: Int(version), source: o["source"]?.string ?? "", checked: o["checked"]?.bool == true,
                    steps: steps.compactMap { s in
                        guard let s = s.object, let name = s["name"]?.string else { return nil }
                        return LadderChart.Step(
                            name: name, forms: (s["forms"]?.array ?? []).compactMap(\.string),
                            examples: (s["examples"]?.array ?? []).compactMap(\.string))
                    })
            })
    }

    public func chart(id: String, version: Int) -> LadderChart? { charts.first { $0.id == id && $0.version == version } }

    /// Whether any chart may act, so a step is worth confirming against it.
    public var hasChecked: Bool { charts.contains(where: \.checked) }
}

/// Whether a step may act at all: the household's schema gate. Closed while any member's phone may run the frozen
/// app; open at once for a person with no household.
public enum LadderGate: Equatable, Sendable { case open, closed }

/// Where a child's stored step stands, the first reason it does not act winning.
public enum LadderState: Equatable, Sendable {
    /// No ladder, or step 0.
    case off
    /// Not confirmed in this app against a chart this build holds (no `confirmedAt`, no or an unknown chart, a
    /// step above the chart's top). A frozen-app step, or a frozen-app rewrite, lands here.
    case unconfirmed
    /// Confirmed against a chart nobody has checked against the published one yet.
    case chartUnchecked
    /// Set by the parent alone, or with no `by`.
    case notAdvised
    /// `bakedMilk` is false beside a step.
    case noBakedMilk
    /// Everything holds but the household's gate.
    case waitsForGate
    case acting(Int)
}

/// A food as the ladder sees it. `confirmed` false: a form the model drafted that the parent has not confirmed,
/// which counts as none.
public struct LadderFood: Equatable, Sendable {
    public var milkForm: String?
    public var confirmed: Bool
    /// The label says it may contain milk.
    public var mayContainMilk: Bool

    public init(milkForm: String?, confirmed: Bool = true, mayContainMilk: Bool = false) {
        self.milkForm = milkForm
        self.confirmed = confirmed
        self.mayContainMilk = mayContainMilk
    }
}

/// The milk ladder (`food-and-household.md` 11a). Every rule fails towards milk-free, and the server's check is
/// never relaxed to the phone's alone.
public enum MilkLadder {
    /// The chart a child's step names, when this build holds that chart and version.
    public static func chart(_ child: Dependent, table: LadderTable) -> LadderChart? {
        guard let ref = child.ladder?.chart else { return nil }
        return table.chart(id: ref.id, version: Int(ref.version))
    }

    public static func state(_ child: Dependent, table: LadderTable, gate: LadderGate) -> LadderState {
        guard let ladder = child.ladder, ladder.step > 0 else { return .off }
        guard ladder.confirmedAt != nil, let chart = chart(child, table: table), ladder.step <= chart.steps.count
        else { return .unconfirmed }
        guard chart.checked else { return .chartUnchecked }
        guard ladder.by == .dietitian || ladder.by == .doctor else { return .notAdvised }
        if child.bakedMilk == false { return .noBakedMilk }
        guard gate == .open else { return .waitsForGate }
        return .acting(Int(ladder.step))
    }

    /// The step that acts for `child`: 0 unless the step is 1 to the chart's top in a chart and version this build
    /// holds and a person has checked, was advised by a dietitian or doctor, was confirmed in this app, `bakedMilk`
    /// is not false and the gate is open.
    public static func actingStep(_ child: Dependent, table: LadderTable, gate: LadderGate) -> Int {
        if case .acting(let step) = state(child, table: table, gate: gate) { step } else { 0 }
    }

    /// The "confirm the step" Need's test: a stored step with no confirm or no chart this build holds. A step that
    /// does not act for another reason (who advised it, baked milk, the gate) is not asked about again.
    public static func awaitsConfirm(_ child: Dependent, table: LadderTable) -> Bool {
        state(child, table: table, gate: .open) == .unconfirmed
    }

    /// Whether a food of `form` may be offered to a child allergic to milk whose acting step is `step` on `chart`.
    /// A food with no form is never offered, at any step.
    public static func allows(_ form: MilkForm?, step: Int, chart: LadderChart?) -> Bool {
        guard let form else { return false }
        if form == .free { return true }
        guard case .form(let id) = form, let chart, step >= 1, step <= chart.steps.count else { return false }
        return chart.steps[step - 1].forms.contains(id)
    }

    /// `ladderAllows(child, food)`: the one check every path that offers a child food runs, here and on the server.
    /// A child with no milk allergy is left to the other rules.
    public static func ladderAllows(_ child: Dependent, _ food: LadderFood, table: LadderTable, gate: LadderGate) -> Bool {
        guard ChildFood.allergicToMilk(child) else { return true }
        if food.mayContainMilk && child.mayContain != .allow { return false }
        let step = actingStep(child, table: table, gate: gate)
        return allows(food.confirmed ? MilkForm(food.milkForm) : nil, step: step, chart: step > 0 ? chart(child, table: table) : nil)
    }

    /// A meal several children eat holds only what every one of them may have.
    public static func ladderAllows(_ children: [Dependent], _ food: LadderFood, table: LadderTable, gate: LadderGate) -> Bool {
        children.allSatisfy { ladderAllows($0, food, table: table, gate: gate) }
    }

    /// A dish's form: the highest of its ingredients', and none if any ingredient has none. A form ranks by the
    /// first step of `chart` that allows it; one the chart does not hold is unknown, so the dish has none.
    public static func dishForm(_ ingredients: [MilkForm?], chart: LadderChart?) -> MilkForm? {
        guard !ingredients.isEmpty else { return nil }
        var highest: (rank: Int, form: MilkForm) = (0, .free)
        for ingredient in ingredients {
            guard let ingredient else { return nil }
            guard case .form(let id) = ingredient else { continue }
            guard let rank = chart?.steps.firstIndex(where: { $0.forms.contains(id) }).map({ $0 + 1 }) else { return nil }
            if rank > highest.rank { highest = (rank, ingredient) }
        }
        return highest.form
    }

    /// After a step is lowered: the meals of `plan` that `child` eats and may no longer have, to take off the plan
    /// and show as "Needs a swap". Runs on the device, offline.
    public static func needsSwap(_ plan: MealPlan, extras: MealExtras?, childID: String, step: Int, chart: LadderChart?)
        -> [PlannedMealRef]
    {
        PlannedMealRef.all(in: plan).filter { ref, meal in
            meal.children.contains { $0.id == childID } && !allows(MilkForm(extras?[ref.id]?.milkForm), step: step, chart: chart)
        }.map(\.ref)
    }

    /// The re-check after a lowering, offline: `needsSwap` at the new acting step, and nothing when the acting step
    /// did not drop. A step that never acted (the gate shut, no chart) left the plan as strict as it is now, so a
    /// lowering there takes nothing off a shared plan.
    public static func afterLowering(
        _ plan: MealPlan, extras: MealExtras?, childID: String, before: Dependent, after: Dependent, table: LadderTable,
        gate: LadderGate
    ) -> [PlannedMealRef] {
        let was = actingStep(before, table: table, gate: gate), now = actingStep(after, table: table, gate: gate)
        guard now < was, ChildFood.allergicToMilk(after) else { return [] }
        return needsSwap(plan, extras: extras, childID: childID, step: now, chart: now > 0 ? chart(after, table: table) : nil)
    }

    /// The forms `to` allows that `from` does not, for the raise confirm: the examples of each step passed.
    public static func newlyAllowed(from: Int, to: Int, chart: LadderChart) -> [String] {
        guard to > from, to <= chart.steps.count else { return [] }
        let before = Set(from >= 1 ? chart.steps[from - 1].examples : [])
        var seen = before
        return chart.steps[max(from, 0)..<to].flatMap(\.examples).filter { seen.insert($0).inserted }
    }
}

/// The frozen app's food rules for a child (`child_food.dart`, the same lists as `functions/coach/children.js`,
/// pinned by the fixture's `childFood`): allergens, under-5 and under-16 foods, unchecked products. Every list is
/// lower case and matched as whole words, a plural too, so "butternut" is not butter and "eggplant" is not egg.
public enum ChildFood {
    public struct Refusal: Equatable, Sendable {
        /// `child_allergen`, `child_food` or `child_unverified`.
        public var code: String
        public var word: String?
        public var instead: String?
    }

    /// Words a child's plate refuses, the words that excuse one, and the hint's way out.
    public struct Rule: Equatable, Sendable {
        public var words: [String]
        public var instead: String
        public var before: [String]
        public var after: [String]
    }

    /// What a label calls cow's milk protein, with the named cheeses and dishes a label's word list misses.
    /// Lactose-free, goat's and sheep's milk hold it too: "milk" in them is never excused.
    public static let milk: [String] = ["milk", "dairy", "buttermilk", "butter", "buttered", "buttery", "butterfat", "ghee", "cream", "creamed", "creamy", "crème fraîche", "creme fraiche", "cheese", "cheesy", "curd", "yoghurt", "yogurt", "fromage frais", "casein", "caseinate", "whey", "lactalbumin", "lactoglobulin", "lactoferrin", "lactose", "margarine", "custard", "kefir", "quark", "skyr", "labneh", "paneer", "ricotta", "mascarpone", "mozzarella", "parmesan", "cheddar", "feta", "halloumi", "brie", "camembert", "gouda", "edam", "emmental", "gruyère", "gruyere", "stilton", "burrata", "pecorino", "béchamel", "bechamel", "tzatziki", "raita", "lassi", "ice cream", "cheesecake", "cheeseburger", "milkshake", "buttercream", "butterscotch", "shortbread"]
    public static let soya: [String] = ["soya", "soy", "soybean", "edamame", "tofu", "tempeh", "miso", "tamari"]
    public static let egg: [String] = ["egg", "mayonnaise", "mayo", "meringue", "albumen"]
    public static let nut: [String] = ["nut", "almond", "cashew", "walnut", "hazelnut", "pecan", "pistachio", "macadamia", "brazil nut", "praline", "marzipan", "frangipane"]
    public static let peanut: [String] = ["peanut", "groundnut", "monkey nut", "satay"]
    public static let sesame: [String] = ["sesame", "tahini", "halva", "hummus"]
    /// Other names a parent may give an allergy, to the name its words are under.
    public static let synonyms: [String: String] = ["dairy": "milk", "cow's milk": "milk", "cows milk": "milk", "cows' milk": "milk", "cow milk": "milk", "milk protein": "milk", "cow's milk protein": "milk", "cows milk protein": "milk", "cmpa": "milk", "cmpi": "milk", "soy": "soya", "soybean": "soya", "soya bean": "soya", "soy bean": "soya", "tree nut": "nut", "tree-nut": "nut", "groundnut": "peanut"]
    /// A milk word is excused only right after one of these ("oat milk", "coconut cream", "peanut butter", "bean
    /// curd"), or right before one of `milkAfter`.
    public static let plant: [String] = ["oat", "oats", "almond", "coconut", "soya", "soy", "rice", "hemp", "pea", "cashew", "hazelnut", "peanut", "nut", "cocoa", "shea", "plant", "plant-based", "vegan", "dairy-free", "dairy free", "milk-free", "bean"]
    public static let milkAfter: [String] = ["-free", " free", " bean", " beans", " of tartar"]
    /// Foods whose ingredient lists vary and often hold milk: on the plate of a child with a milk allergy only by a
    /// free-from name or one the parent recorded as checked.
    public static let unverified: [String] = ["bread", "roll", "brioche", "naan", "pesto", "chocolate", "biscuit", "cake", "cracker", "pastry", "croissant", "pancake", "waffle", "crumpet", "wrap", "breadcrumbs", "batter", "fish finger", "nugget", "spread", "sauce mix", "flatbread", "breadstick", "scone", "muffin"]
    public static let freeFrom: [String] = ["dairy-free", "dairy free", "milk-free", "milk free", "free-from", "free from", "vegan"]
    /// What no child under 5 eats (NHS foods to avoid; FSA choking hazards; First Steps).
    public static let underFive: [Rule] = [
        Rule(words: ["rice milk", "rice drink"], instead: "no rice drink under 5: an unsweetened fortified oat drink instead", before: [], after: []),
        Rule(words: ["nut", "peanut", "almond", "cashew", "walnut", "hazelnut", "pecan", "pistachio", "macadamia", "brazil nut", "pine nut"], instead: "no whole nuts under 5: ground nuts or a smooth nut butter spread thinly, if they eat nuts", before: ["ground", "crushed", "milled"], after: [" butter", " flour", " milk", " drink", " oil", " paste", " extract"]),
        Rule(words: ["honey", "syrup", "sugar", "icing", "juice", "jam"], instead: "no added sugar, honey or juice: sweeten with whole fruit", before: ["lemon", "lime"], after: [" snap"]),
        Rule(words: ["salt", "salted", "salty", "stock", "bouillon", "gravy", "soy sauce", "fish sauce", "bacon", "ham", "gammon", "salami", "chorizo", "pepperoni", "pancetta", "prosciutto", "sausage", "crisps"], instead: "no added salt, stock, gravy or processed meat: plate their portion before seasoning, water for stock", before: [], after: []),
        Rule(words: ["jelly cube"], instead: "no raw jelly cubes: jelly made up as the packet says", before: [], after: []),
    ]
    /// What no child under 16 eats (NHS: mercury).
    public static let underSixteen: [Rule] = [
        Rule(words: ["shark", "swordfish", "marlin"], instead: "no shark, swordfish or marlin under 16", before: [], after: []),
    ]

    /// An allergy's own words by the name it is given; any other allergy is its name and the parent's aliases.
    public static let allergenWords: [String: [String]] = [
        "milk": milk, "soya": soya, "egg": egg, "nut": nut, "peanut": peanut, "sesame": sesame,
    ]

    /// Dart's `_lower`: lower case, curly apostrophes straightened, runs of whitespace one space.
    static func lower(_ s: String) -> String {
        s.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
    }

    static func trimmed(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The name an allergy's words are under: synonyms folded, a plural made singular ("eggs", "tree nuts").
    public static func canonicalAllergen(_ name: String) -> String {
        let n = trimmed(lower(name))
        if allergenWords[n] != nil || synonyms[n] != nil { return synonyms[n] ?? n }
        let one = n.utf16.count > 3 && n.hasSuffix("s") ? String(n.dropLast()) : n
        return synonyms[one] ?? one
    }

    public static func allergicToMilk(_ child: Dependent) -> Bool {
        child.allergies.contains { canonicalAllergen($0.name) == "milk" }
    }

    private static let letters = "a-z0-9\u{E0}-\u{FF}"

    /// The first of `words` that `name` holds and is not excused: a word right before it in `before`, or right
    /// after it starting `after`.
    public static func firstHit(_ name: String, _ words: [String], before: [String] = [], after: [String] = []) -> String? {
        let n = lower(name) as NSString
        for word in words {
            let pattern = "(?<![\(letters)])\(NSRegularExpression.escapedPattern(for: word))(?:e?s)?(?![\(letters)])"
            guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            for m in re.matches(in: n as String, range: NSRange(location: 0, length: n.length)) {
                let head = n.substring(to: m.range.location).replacingOccurrences(of: #"\s+$"#, with: "", options: .regularExpression)
                let tail = n.substring(from: m.range.location + m.range.length)
                if before.contains(where: { head == $0 || head.hasSuffix(" \($0)") || head.hasSuffix("-\($0)") }) { continue }
                if after.contains(where: { tail.hasPrefix($0) }) { continue }
                return word
            }
        }
        return nil
    }

    /// The milk word `name` holds, plant versions excused; nil when none.
    public static func milkWord(in name: String) -> String? { firstHit(name, milk, before: plant, after: milkAfter) }

    /// Whole months from `born` to `today`, 0 to 215: `Dependent.ageMonths` on master.
    public static func ageMonths(born: DayKey, today: DayKey) -> Int {
        var months = (today.year - born.year) * 12 + today.month - born.month
        if today.day < born.day { months -= 1 }
        return min(max(months, 0), 215)
    }

    /// Why `name`, on a meal `child` eats, is refused, or nil. A child whose birthday does not read is checked as
    /// under 5.
    public static func refusal(_ name: String, child: Dependent, today: DayKey) -> Refusal? {
        for allergy in child.allergies {
            let key = canonicalAllergen(allergy.name)
            let isMilk = key == "milk"
            let words = (allergenWords[key] ?? [key]) + allergy.aliases.map { trimmed(lower($0)) }
            let hit =
                isMilk
                ? firstHit(name, words, before: plant, after: milkAfter) : firstHit(name, words, after: ["-free", " free"])
            if let hit {
                return Refusal(
                    code: "child_allergen", word: hit,
                    instead: isMilk
                        ? "a plant version by name (oat drink, dairy-free spread, soya yoghurt where soya is allowed)"
                        : "leave it out of their portion")
            }
        }
        let soyaListed = child.allergies.contains { canonicalAllergen($0.name) == "soya" || $0.aliases.contains("soya") }
        if child.soya == false && !soyaListed, let hit = firstHit(name, soya, after: ["-free", " free"]) {
            return Refusal(code: "child_allergen", word: hit, instead: "leave it out of their portion")
        }
        let age = DayKey(parsing: child.born).map { ageMonths(born: $0, today: today) } ?? 0
        for rule in (age < 60 ? underFive : []) + (age < 192 ? underSixteen : []) {
            if let hit = firstHit(name, rule.words, before: rule.before, after: rule.after) {
                return Refusal(code: "child_food", word: hit, instead: rule.instead)
            }
        }
        if allergicToMilk(child) {
            let n = trimmed(lower(name))
            let checked = child.checked.contains { trimmed(lower($0)) == n }
            if let hit = firstHit(name, unverified), !checked, !freeFrom.contains(where: { n.contains($0) }) {
                return Refusal(
                    code: "child_unverified", word: hit,
                    instead: "name it dairy-free (\"dairy-free \(hit)\") or use one they recorded as checked")
            }
        }
        return nil
    }

    /// As `refusal(_:child:today:)`, today taken from `now` in this phone's time zone.
    public static func refusal(_ name: String, child: Dependent, now: Date) -> Refusal? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let c = calendar.dateComponents([.year, .month, .day], from: now)
        guard let today = DayKey(year: c.year!, month: c.month!, day: c.day!) else {
            return Refusal(code: "child_unverified", word: nil, instead: nil)
        }
        return refusal(name, child: child, today: today)
    }
}
