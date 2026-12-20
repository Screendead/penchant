import Foundation
import Store
import Testing

@testable import Engine

/// The plan checks are master's, in master's order: every `set_meal_plan` of the coach fixture's train7 to train9
/// cases is turned into the stored shape (the action's `you`, `partner` and `c1` keys made uids and document ids, as
/// master's `rekeyed` does) and must meet the fixture's first refusal. Cases whose refusal is the action's shape,
/// an app too old, or a cut feature (buying level, prices, budget) are the server's alone.
@Suite struct PlanCheckTests {
    static let fixture: JSONObject = {
        let data = try! Data(contentsOf: MilkLadderTests.root.appendingPathComponent("functions/coach_talk_fixture.json"))
        return try! JSON.decode(data).object!
    }()

    static let you = "uid-you"
    static let partner = "uid-partner"
    static let now = ISO8601DateFormatter().date(from: "2026-12-09T18:00:00Z")!
    static let london = TimeZone(identifier: "Europe/London")!
    static let today = DayKey(parsing: "2026-12-09")!
    static let serverOnly: Set<String> = ["shape", "needs_update", "kitchen_only", "prices", "over_budget", "no_item"]

    static func stored(_ action: JSONObject) -> JSONObject {
        func who(_ k: String) -> String { k == "you" ? you : k == "partner" ? partner : k }
        var o = JSONObject()
        for (k, v) in action {
            switch k {
            case "type": continue
            case "partnerKcal": o["kcals"] = .object(JSONObject(entries: [(partner, v)]))
            case "days":
                o["days"] = .array(
                    v.array!.map { d in
                        var day = d.object!
                        day["meals"] = .array(
                            (day["meals"]?.array ?? []).map { m in
                                var meal = m.object!
                                if let p = meal["portions"]?.object {
                                    meal["portions"] = .object(
                                        JSONObject(entries: p.entries.map { (who($0.key), $0.value.object?["servings"] ?? .null) }))
                                }
                                if let c = meal["cook"]?.string {
                                    meal["cook"] = .array((c == "both" ? [you, partner] : [who(c)]).map(JSONValue.string))
                                }
                                return .object(meal)
                            })
                        return .object(day)
                    })
            default: o[k] = v
            }
        }
        o["at"] = .int(1)
        return o
    }

    static func child(_ d: JSONObject) -> (String, Dependent) {
        let months = Int(d["ageMonths"]!.int!)
        let total = today.year * 12 + (today.month - 1) - months
        let born = DayKey(year: total / 12, month: total % 12 + 1, day: today.day)!
        var o = JSONObject([
            "v": .int(1), "name": .string("Child"), "born": .string(born.text), "eats": d["eats"]!, "nameToCoach": .bool(false),
            "at": .int(1),
        ])
        for k in ["allergies", "soya", "snacks", "checked", "mayContain", "texture"] { if let v = d[k] { o[k] = v } }
        return (d["ref"]!.string!, Dependent.read(.object(o))!)
    }

    static func input(_ context: JSONObject) -> PlanCheckInput {
        var input = PlanCheckInput(now: now, zone: london, person: you)
        input.targets[you] = MealTargets.read(context["kitchen"]?.object?["targets"])
        func answer(_ id: String) -> String? {
            context["intake"]?.object?["answers"]?.array?.first { $0.object?["id"]?.string == id }?.object?["a"]?.string
        }
        input.avoidAnswered = PlanCheck.avoidSays(answer("diet.avoid"))
        if answer("body.dairyFree") == "Yes" { input.milkFree.insert(you) }
        if let h = context["household"]?.object {
            input.household = .household(hid: "h1", members: [you, partner])
            let p = h["partner"]?.object
            input.targets[partner] = MealTargets.read(p?["targets"])
            if PlanCheck.avoidSays(p?["diet"]?.object?["avoid"]?.string) { input.avoidAnswered = true }
            if p?["diet"]?.object?["dairyFree"] == .bool(true) { input.milkFree.insert(partner) }
        }
        input.children = (context["dependents"]?.array ?? []).map { child($0.object!) }
        return input
    }

    @Test func everyPlanCaseMeetsTheFixturesFirstRefusal() {
        var checked = 0
        for case .object(let c) in Self.fixture["cases"]!.array! {
            guard let actions = c["reply"]?.object?["actions"]?.array, let expect = c["actions"]?.array,
                c["context"]?.object?["caps"]?.array?.contains(.string("train7")) == true
            else { continue }
            let input = Self.input(c["context"]!.object!)
            for (action, want) in zip(actions, expect) where action.object?["type"]?.string == "set_meal_plan" {
                let code = want.string
                if let code, Self.serverOnly.contains(code) { continue }
                let name = c["name"]!.string!
                guard let plan = MealPlan.read(.object(Self.stored(action.object!))) else {
                    Issue.record("\(name): the stored reader refuses a plan the fixture expects \(code ?? "to pass")")
                    continue
                }
                #expect(PlanCheck.refusal(plan, input)?.code == code, "\(name)")
                checked += 1
            }
        }
        #expect(checked >= 30)
    }

    @Test func termsMatchAsWholeWordsAndPlurals() {
        #expect(PlanCheck.holdsTerm("Mushroom risotto", "mushrooms"))
        #expect(PlanCheck.holdsTerm("Peanut noodles", "peanut"))
        #expect(PlanCheck.holdsTerm("Tomatoes on toast", "tomato"))
        #expect(!PlanCheck.holdsTerm("Peanuts", "pea"))
        #expect(!PlanCheck.holdsTerm("Chickpea curry", "pea"))
        #expect(PlanCheck.avoidSays("Mushrooms"))
        #expect(!PlanCheck.avoidSays(" None. "))
        #expect(!PlanCheck.avoidSays("n/a"))
    }

    @Test func aDayChosenByHandIsHeldOnlyToTheSafetyChecks() {
        var plan = PlanFixtures.plan(dinners: [("2026-12-08", "Chilli"), ("2026-12-10", "Salmon traybake")])
        var input = PlanCheckInput(now: Self.now, zone: Self.london, person: Self.you)
        #expect(PlanCheck.refusal(plan, input)?.code == "past")
        input.byHand = "2026-12-10"
        #expect(PlanCheck.refusal(plan, input) == nil)
        plan.avoid = ["salmon"]
        #expect(PlanCheck.refusal(plan, input)?.code == "avoid")
        input.byHand = "2026-12-08"
        plan.avoid = []
        #expect(PlanCheck.refusal(plan, input)?.code == "past")
    }

    @Test func aMealAMilkAllergicChildEatsNeedsAFormTheirStepAllows() {
        let plan = PlanFixtures.plan(dinners: [("2026-12-10", "Salmon traybake")], children: ["c1"])
        var input = PlanCheckInput(now: Self.now, zone: Self.london, person: Self.you)
        input.byHand = "2026-12-10"
        input.children = [Self.child(JSONObject(["ref": .string("c1"), "ageMonths": .int(30), "eats": .bool(true),
            "allergies": .array([.object(JSONObject(["name": .string("milk"), "kind": .string("ige")]))])]))]
        #expect(PlanCheck.refusal(plan, input) == nil)
        input.ladderTable = .empty
        let refused = PlanCheck.refusal(plan, input)
        #expect(refused?.code == "ladder_disallowed")
        #expect(refused?.child == "c1")
        #expect(PlanCheck.words(refused!, childName: { _ in "Sam" }) == "Not on Sam's step yet.")
        let id = PlannedMealRef(week: "2026-12-07", day: "2026-12-10", slot: .dinner, name: "Salmon traybake").id
        input.extras = MealExtras.read(.object(JSONObject(["v": .int(1), "meals": .object(JSONObject(entries: [
            (id, .object(JSONObject(["milkForm": .string("free")]))),
        ]))])))
        #expect(PlanCheck.refusal(plan, input) == nil)
    }
}
