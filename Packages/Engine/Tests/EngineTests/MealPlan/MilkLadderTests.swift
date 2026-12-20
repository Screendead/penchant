import Foundation
import Store
import Testing

@testable import Engine

/// `fixtures/food/ladder_fixture.json` (food-and-household.md 11a), the cases `npm --prefix functions test` runs too.
@Suite struct MilkLadderTests {
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    static let fixture: JSONObject = {
        let data = try! Data(contentsOf: root.appendingPathComponent("fixtures/food/ladder_fixture.json"))
        return try! JSON.decode(data).object!
    }()

    static let table = LadderTable.read(fixture["table"]!)!
    static let cases = fixture["cases"]!.array!.map { $0.object! }

    static let chart = LadderChart(
        id: "test", version: 1, source: "a test chart, not a clinical one",
        steps: [
            .init(name: "Step 1", forms: ["a"], examples: ["A"]), .init(name: "Step 2", forms: ["a", "b"], examples: ["A", "B"]),
        ])

    static func children(_ c: JSONObject) -> [Dependent] {
        (c["children"]?.array ?? c["child"].map { [$0] } ?? []).map { Dependent.read($0)! }
    }

    static func gate(_ c: JSONObject) -> LadderGate { c["gate"]?.string == "closed" ? .closed : .open }

    static func food(_ o: JSONObject?) -> LadderFood {
        LadderFood(
            milkForm: o?["milkForm"]?.string, confirmed: o?["confirmed"]?.bool ?? true,
            mayContainMilk: o?["mayContainMilk"]?.bool ?? false)
    }

    @Test func everyDeviceCaseHolds() {
        var ran = 0, skipped = 0
        for c in Self.cases {
            let name = c["name"]!.string!
            if c["side"] != nil {
                skipped += 1
                continue
            }
            ran += 1
            if c["kind"]?.string == "reader" {
                #expect(Dependent.read(c["child"]!) == nil, "\(name)")
                continue
            }
            let kids = Self.children(c)
            let gate = Self.gate(c)
            if let acting = c["acting"]?.array {
                #expect(kids.map { MilkLadder.actingStep($0, table: Self.table, gate: gate) } == acting.map { Int($0.int!) }, "\(name)")
            }
            switch c["kind"]!.string! {
            case "food":
                let allowed = MilkLadder.ladderAllows(kids, Self.food(c["food"]?.object), table: Self.table, gate: gate)
                #expect(allowed == (c["expect"]!.string == "allowed"), "\(name)")
            case "dish":
                let chart = Self.table.charts.first
                let form = MilkLadder.dishForm(c["ingredients"]!.array!.map { MilkForm($0.string) }, chart: chart)
                if let want = c["form"]?.string { #expect(form?.stored == want, "\(name)") }
                let allowed = MilkLadder.ladderAllows(kids, LadderFood(milkForm: form?.stored), table: Self.table, gate: gate)
                #expect(allowed == (c["expect"]!.string == "allowed"), "\(name)")
            case "lower":
                let child = kids[0]
                let meals = c["meals"]!.array!.map { $0.object! }
                let plan = PlanFixtures.plan(dinners: meals.map { ($0["day"]!.string!, $0["name"]!.string!) }, children: ["c1"])
                let extras = MealExtras(
                    meals: PlannedMealRef.all(in: plan).enumerated().compactMap { i, m in
                        meals[i]["milkForm"]?.string.map { form in
                            var e = MealExtra()
                            e.milkForm = form
                            return (m.ref.id, e)
                        }
                    })
                var lowered = child
                lowered.ladder?.step = c["to"]!.int!
                let swaps = MilkLadder.afterLowering(
                    plan, extras: extras, childID: "c1", before: child, after: lowered, table: Self.table, gate: gate)
                #expect(swaps.map(\.name) == c["expect"]!.array!.map { $0.string! }, "\(name)")
            default:
                Issue.record("unknown kind in \(name)")
            }
        }
        #expect(ran == 30)
        #expect(skipped == 5, "server-only and action cases run elsewhere")
    }

    @Test func theTableCopiesAreIdenticalAndRead() throws {
        let app = try Data(contentsOf: Self.root.appendingPathComponent("App/Children/ladder-charts.json"))
        let server = try Data(contentsOf: Self.root.appendingPathComponent("functions/coach_turn/ladder_charts.json"))
        #expect(app == server)
        #expect(LadderTable.read(try JSON.decode(app)) != nil)
    }

    static let shipped: LadderTable = {
        let data = try! Data(contentsOf: root.appendingPathComponent("App/Children/ladder-charts.json"))
        return LadderTable.read(try! JSON.decode(data))!
    }()

    /// The seed child on step 2 of `chart`, advised by a dietitian and confirmed in this app.
    static func onStep2(of chart: LadderChart) -> Dependent {
        Dependent.read(
            .object(
                JSONObject([
                    "v": .int(1), "name": .string("Sam"), "born": .string("2023-03-14"), "eats": .bool(true),
                    "nameToCoach": .bool(false), "at": .int(1),
                    "allergies": .array([.object(JSONObject(["name": .string("milk"), "kind": .string("ige")]))]),
                    "ladder": .object(
                        JSONObject([
                            "step": .int(2), "by": .string("dietitian"), "confirmedAt": .string("2026-12-01"),
                            "chart": .object(JSONObject(["id": .string(chart.id), "version": .int(Int64(chart.version))])),
                        ])),
                ])))!
    }

    static func check(_ child: Dependent, _ table: LadderTable, _ extras: MealExtras) -> PlanCheckInput {
        var input = PlanCheckInput(now: Date(timeIntervalSince1970: 1_796_731_200), zone: .gmt)
        input.children = [(id: "c", child: child)]
        input.ladderTable = table
        input.ladder = .open
        input.extras = extras
        return input
    }

    @Test func theShippedChartIsTheIMAPLadderAndUnchecked() throws {
        #expect(Self.shipped.charts.count == 1)
        let chart = try #require(Self.shipped.charts.first)
        #expect(chart.id == "imap-milk-ladder" && chart.version == 1)
        #expect(!chart.checked)
        #expect(!Self.shipped.hasChecked)
        #expect(chart.source.contains("CC BY 4.0"))
        #expect(chart.steps.map(\.name) == ["Cookie/Biscuit", "Muffin", "Pancake", "Cheese", "Yoghurt", "Pasteurised milk/suitable infant formula"])
        for (i, step) in chart.steps.enumerated() {
            #expect(step.forms.count == i + 1 && Set(step.forms).count == i + 1)
            if i > 0 { #expect(Array(step.forms.prefix(i)) == chart.steps[i - 1].forms) }
        }
    }

    @Test func anUncheckedChartNeverChangesAPlan() throws {
        let chart = try #require(Self.shipped.charts.first)
        let sam = Self.onStep2(of: chart)
        let muffin = LadderFood(milkForm: chart.steps[1].forms[1])
        #expect(MilkLadder.state(sam, table: Self.shipped, gate: .open) == .chartUnchecked)
        #expect(MilkLadder.actingStep(sam, table: Self.shipped, gate: .open) == 0)
        #expect(!MilkLadder.awaitsConfirm(sam, table: Self.shipped))
        #expect(!MilkLadder.ladderAllows(sam, muffin, table: Self.shipped, gate: .open))
        #expect(MilkLadder.ladderAllows(sam, LadderFood(milkForm: "free"), table: Self.shipped, gate: .open))

        let plan = PlanFixtures.plan(dinners: [("2026-12-10", "Muffins")], children: ["c"])
        let ref = PlannedMealRef.all(in: plan)[0].ref
        var extra = MealExtra()
        extra.milkForm = muffin.milkForm
        let extras = MealExtras(meals: [(ref.id, extra)])
        var lowered = sam
        lowered.ladder?.step = 1
        #expect(
            MilkLadder.afterLowering(
                plan, extras: extras, childID: "c", before: sam, after: lowered, table: Self.shipped, gate: .open
            ).isEmpty)
        #expect(PlanCheck.ladderRefusal(plan, Self.check(sam, Self.shipped, extras))?.code == "ladder_disallowed")
    }

    /// The whole plan check, as the meal week runs it, refuses exactly what it refused with no chart at all.
    @Test func anUncheckedChartChecksAPlanAsNoChartDoes() throws {
        let chart = try #require(Self.shipped.charts.first)
        let sam = Self.onStep2(of: chart)
        let plan = PlanFixtures.plan(dinners: [("2026-12-10", "Rice")], children: ["c"])
        let ref = PlannedMealRef.all(in: plan)[0].ref
        for form in [nil, "free"] + chart.steps.last!.forms {
            var extra = MealExtra()
            extra.milkForm = form
            let extras = MealExtras(meals: [(ref.id, extra)])
            var shipped = Self.check(sam, Self.shipped, extras), empty = Self.check(sam, .empty, extras)
            shipped.byHand = "2026-12-10"
            empty.byHand = "2026-12-10"
            #expect(PlanCheck.refusal(plan, shipped) == PlanCheck.refusal(plan, empty), "\(form ?? "none")")
            #expect((PlanCheck.refusal(plan, shipped)?.code == "ladder_disallowed") == (form != "free"), "\(form ?? "none")")
        }
    }

    @Test func aCheckedChartActs() throws {
        var chart = try #require(Self.shipped.charts.first)
        chart.checked = true
        let table = LadderTable(charts: [chart])
        let sam = Self.onStep2(of: chart)
        #expect(MilkLadder.actingStep(sam, table: table, gate: .open) == 2)
        #expect(MilkLadder.ladderAllows(sam, LadderFood(milkForm: chart.steps[1].forms[1]), table: table, gate: .open))
        #expect(!MilkLadder.ladderAllows(sam, LadderFood(milkForm: chart.steps[2].forms[2]), table: table, gate: .open))

        let plan = PlanFixtures.plan(dinners: [("2026-12-10", "Muffins")], children: ["c"])
        let ref = PlannedMealRef.all(in: plan)[0].ref
        var extra = MealExtra()
        extra.milkForm = chart.steps[1].forms[1]
        let extras = MealExtras(meals: [(ref.id, extra)])
        #expect(PlanCheck.ladderRefusal(plan, Self.check(sam, table, extras)) == nil)
        var lowered = sam
        lowered.ladder?.step = 1
        #expect(
            MilkLadder.afterLowering(plan, extras: extras, childID: "c", before: sam, after: lowered, table: table, gate: .open)
                == [ref])
    }

    @Test func aFoodWithNoFormIsNeverOffered() {
        #expect(!MilkLadder.allows(nil, step: 2, chart: Self.chart))
        #expect(!MilkLadder.allows(MilkForm(""), step: 2, chart: Self.chart))
    }

    @Test func aStepAllowsOnlyTheFormsItLists() {
        #expect(MilkLadder.allows(.free, step: 0, chart: nil))
        #expect(MilkLadder.allows(.form("a"), step: 1, chart: Self.chart))
        #expect(!MilkLadder.allows(.form("b"), step: 1, chart: Self.chart))
        #expect(MilkLadder.allows(.form("b"), step: 2, chart: Self.chart))
        #expect(!MilkLadder.allows(.form("a"), step: 0, chart: Self.chart))
        #expect(!MilkLadder.allows(.form("a"), step: 3, chart: Self.chart))
        #expect(!MilkLadder.allows(.form("a"), step: 1, chart: nil))
    }

    @Test func anEmptyTableMakesEveryStepActAsNone() {
        #expect(LadderTable.empty.chart(id: "test", version: 1) == nil)
        for c in Self.cases where c["kind"]?.string == "food" && c["side"] == nil {
            for kid in Self.children(c) { #expect(MilkLadder.actingStep(kid, table: .empty, gate: .open) == 0) }
        }
    }

    @Test func onlyAMissingConfirmOrChartAsksForAConfirm() {
        let byParent = Self.cases.first { $0["name"]?.string == "Step 2 set by the parent" }!
        let unconfirmed = Self.cases.first { $0["name"]?.string?.hasPrefix("Step 2 with no confirmedAt") == true }!
        #expect(!MilkLadder.awaitsConfirm(Self.children(byParent)[0], table: Self.table))
        #expect(MilkLadder.awaitsConfirm(Self.children(unconfirmed)[0], table: Self.table))
    }

    @Test func aRaiseNamesWhatItNewlyAllows() {
        let chart = Self.table.charts[0]
        #expect(MilkLadder.newlyAllowed(from: 1, to: 3, chart: chart) == ["Test food B", "Test food C"])
        #expect(MilkLadder.newlyAllowed(from: 0, to: 1, chart: chart) == ["Test food A"])
        #expect(MilkLadder.newlyAllowed(from: 3, to: 1, chart: chart).isEmpty)
    }

    @Test func loweringTakesOffEveryMealTheChildMayNoLongerHave() {
        let plan = PlanFixtures.plan(dinners: [("2026-12-10", "Lasagne"), ("2026-12-11", "Dal")], children: ["c"])
        let lasagne = PlannedMealRef(week: "2026-12-07", day: "2026-12-10", slot: .dinner, name: "Lasagne")
        let dal = PlannedMealRef(week: "2026-12-07", day: "2026-12-11", slot: .dinner, name: "Dal")
        var b = MealExtra()
        b.milkForm = "b"
        var free = MealExtra()
        free.milkForm = "free"
        let extras = MealExtras(meals: [(lasagne.id, b), (dal.id, free)])
        #expect(MilkLadder.needsSwap(plan, extras: extras, childID: "c", step: 2, chart: Self.chart).isEmpty)
        #expect(MilkLadder.needsSwap(plan, extras: extras, childID: "c", step: 1, chart: Self.chart) == [lasagne])
        #expect(MilkLadder.needsSwap(plan, extras: nil, childID: "c", step: 2, chart: Self.chart) == [lasagne, dal])
    }

    /// Random foods (unknown and drafted forms included), children and step records: whatever `ladderAllows` lets
    /// onto a child's plate is milk-free or a form the child's acting step lists, and nothing it lets through holds
    /// a form above that step.
    @Test func noChildIsOfferedAFormAboveTheirActingStep() {
        var rng = SplitMix(seed: 20_261_217)
        let forms: [String?] = [nil, "free", "a", "b", "c", "d", "e", "f", "z"]
        let bys: [String?] = [nil, "dietitian", "doctor", "parent"]
        for _ in 0..<2000 {
            var ladder = JSONObject(["step": .int(Int64(rng.next(9)) - 1)])
            if let by = bys[rng.next(bys.count)] { ladder["by"] = .string(by) }
            if rng.next(4) > 0 { ladder["chart"] = .object(JSONObject(["id": .string("test-chart"), "version": .int(Int64(rng.next(3)))])) }
            if rng.next(4) > 0 { ladder["confirmedAt"] = .string("2026-12-01") }
            var o = JSONObject([
                "v": .int(1), "name": .string("Sam"), "born": .string("2023-03-14"), "eats": .bool(true),
                "nameToCoach": .bool(false), "at": .int(1), "ladder": .object(ladder),
            ])
            if rng.next(5) > 0 { o["allergies"] = .array([.object(JSONObject(["name": .string("milk"), "kind": .string("ige")]))]) }
            if rng.next(4) == 0 { o["bakedMilk"] = .bool(rng.next(2) == 0) }
            let mayContain = ["avoid", "allow", "ask", nil][rng.next(4)]
            if let mayContain { o["mayContain"] = .string(mayContain) }
            guard let child = Dependent.read(.object(o)) else { continue }
            let gate: LadderGate = rng.next(3) == 0 ? .closed : .open
            let food = LadderFood(milkForm: forms[rng.next(forms.count)], confirmed: rng.next(5) > 0, mayContainMilk: rng.next(6) == 0)
            guard MilkLadder.ladderAllows(child, food, table: Self.table, gate: gate), ChildFood.allergicToMilk(child) else { continue }
            #expect(food.confirmed)
            #expect(!food.mayContainMilk || child.mayContain == .allow)
            if food.milkForm == "free" { continue }
            let step = MilkLadder.actingStep(child, table: Self.table, gate: gate)
            #expect(step >= 1 && gate == .open && child.bakedMilk != false)
            #expect(child.ladder?.by == .dietitian || child.ladder?.by == .doctor)
            #expect(child.ladder?.confirmedAt != nil && child.ladder?.chart == LadderChartRef(id: "test-chart", version: 1))
            #expect(food.milkForm.map { $0 >= "a" && $0 < String(UnicodeScalar(UInt8(97 + step))) } == true)
        }
    }
}

struct SplitMix {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next(_ bound: Int) -> Int {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return Int((z ^ (z >> 31)) % UInt64(bound))
    }
}
