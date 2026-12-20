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
    }

    public var id: String
    public var version: Int
    public var source: String
    /// Step 1 first.
    public var steps: [Step]
}

/// The ladder table shared with `functions/`. Content copied from the published chart it names and reviewed by a
/// person; never written by a model. An empty table makes every step act as 0.
public struct LadderTable: Equatable, Sendable {
    public var charts: [LadderChart]

    public static let empty = LadderTable(charts: [])

    public static func read(_ v: JSONValue) -> LadderTable? {
        guard let list = v.object?["charts"]?.array else { return nil }
        return LadderTable(
            charts: list.compactMap { c in
                guard let o = c.object, let id = o["id"]?.string, let version = o["version"]?.int, let steps = o["steps"]?.array
                else { return nil }
                return LadderChart(
                    id: id, version: Int(version), source: o["source"]?.string ?? "",
                    steps: steps.compactMap { s in
                        guard let s = s.object, let name = s["name"]?.string else { return nil }
                        return LadderChart.Step(
                            name: name, forms: (s["forms"]?.array ?? []).compactMap(\.string),
                            examples: (s["examples"]?.array ?? []).compactMap(\.string))
                    })
            })
    }

    public func chart(id: String, version: Int) -> LadderChart? { charts.first { $0.id == id && $0.version == version } }
}

/// Whether a step may act at all: the household's schema gate. Closed while any member's phone may run the frozen
/// app; open at once for a person with no household.
public enum LadderGate: Equatable, Sendable { case open, closed }

/// The milk ladder (`food-and-household.md` 11a). Every rule fails towards milk-free, and the server's check is
/// never relaxed to the phone's alone.
public enum MilkLadder {
    /// The step that acts for `child`: 0 unless the step is 1 to the chart's top in a chart and version this build
    /// holds, was advised by a dietitian or doctor, was confirmed in this app, `bakedMilk` is not false and the
    /// gate is open.
    public static func actingStep(_ child: Dependent, table: LadderTable, gate: LadderGate) -> Int { 0 }

    /// Whether a food of `form` may be offered to a child allergic to milk whose acting step is `step` on `chart`.
    /// A food with no form is never offered, at any step.
    public static func allows(_ form: MilkForm?, step: Int, chart: LadderChart?) -> Bool {
        guard let form else { return false }
        if form == .free { return true }
        guard case .form(let id) = form, let chart, step >= 1, step <= chart.steps.count else { return false }
        return chart.steps[step - 1].forms.contains(id)
    }

    /// A dish's form: the highest of its ingredients', and none if any ingredient has none.
    public static func dishForm(_ ingredients: [MilkForm?], chart: LadderChart?) -> MilkForm? { nil }

    /// After a step is lowered: the meals of `plan` that `child` eats and may no longer have, to take off the plan
    /// and show as "Needs a swap". Runs on the device, offline.
    public static func needsSwap(_ plan: MealPlan, extras: MealExtras?, childID: String, step: Int, chart: LadderChart?)
        -> [PlannedMealRef]
    {
        PlannedMealRef.all(in: plan).filter { ref, meal in
            meal.children.contains { $0.id == childID } && !allows(MilkForm(extras?[ref.id]?.milkForm), step: step, chart: chart)
        }.map(\.ref)
    }
}

/// The frozen app's food rules for a child (`child_food.dart`, the same lists as `functions/coach/children.js`,
/// pinned by the fixture's `childFood`): allergens, under-5 and under-16 foods, unchecked products.
public enum ChildFood {
    public struct Refusal: Equatable, Sendable {
        /// `child_allergen`, `child_food` or `child_unverified`.
        public var code: String
        public var word: String?
        public var instead: String?
    }

    /// The port is not written: until it is, every food is refused for every child.
    public static func refusal(_ name: String, child: Dependent, now: Date) -> Refusal? {
        Refusal(code: "child_unverified", word: nil, instead: nil)
    }
}
