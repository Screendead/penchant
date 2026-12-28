import Foundation
import Store
import Testing

@testable import Actions

/// The children's actions: what only the parent may set, the ladder's raise confirm, and the frozen app's keys kept.
@Suite struct ChildActionTests {
    static let fixture: JSONObject = {
        let url = ActionFixtures.directory.deletingLastPathComponent().appendingPathComponent("food/ladder_fixture.json")
        return try! JSON.decode(try! Data(contentsOf: url)).object!
    }()

    static let testChart = ChildSetLadder.Input.Chart(id: "test-chart", version: 1)

    static func child(_ ladder: JSONObject? = nil, extra: [(String, JSONValue)] = []) -> JSONObject {
        var o = JSONObject([
            "v": .int(1), "name": .string("Sam"), "born": .string("2023-03-14"),
            "allergies": .array([.object(JSONObject(["name": .string("milk"), "kind": .string("non_ige")]))]), "eats": .bool(true),
            "nameToCoach": .bool(false), "at": .int(1),
        ])
        if let ladder { o["ladder"] = .object(ladder) }
        for (k, v) in extra { o[k] = v }
        return o
    }

    static func confirmed(_ step: Int64) -> JSONObject {
        JSONObject([
            "step": .int(step), "at": .string("2026-11-02"), "by": .string("dietitian"),
            "chart": .object(JSONObject(["id": .string("test-chart"), "version": .int(1)])), "confirmedAt": .string("2026-12-01"),
        ])
    }

    static func world(_ docs: [ShelfDoc], home: ShelfHome = .own(uid: World.person)) async -> (MemoryJournal, ActionRunner, MemoryFoodShelves) {
        let j = MemoryJournal(sealer: World.sealer, now: World.now)
        let shelves = MemoryFoodShelves(home: home, docs: docs)
        await j.use(shelves)
        return (j, ActionRunner(journal: j, sealer: World.sealer), shelves)
    }

    static func kid(_ body: JSONObject, id: String = "c1", rev: Int64? = nil) -> ShelfDoc {
        ShelfDoc(shelf: .dependents, id: id, body: body, rev: rev, createdAtMs: 1)
    }

    static func stored(_ shelves: MemoryFoodShelves, _ id: String = "c1") async -> JSONObject? {
        await shelves.read(.dependents).first { $0.id == id }?.body
    }

    @Test func theFixturesRaisesNeedTheConfirm() async throws {
        let raises = Self.fixture["cases"]!.array!.compactMap(\.object).filter { $0["kind"]?.string == "raise" }
        #expect(raises.count == 2)
        for c in raises {
            let (_, runner, shelves) = await Self.world([Self.kid(c["child"]!.object!)])
            let to = c["to"]!.int!
            let receipt = try await runner.run(
                ChildSetLadder.self,
                .init(childId: "c1", step: to, by: .dietitian, chart: Self.testChart, confirm: c["confirm"]?.int), ctx: World.ctx())
            let ladder = await Self.stored(shelves)?["ladder"]?.object
            if c["expect"]!.string == "unchanged" {
                #expect(receipt.outcome == .refused([.bounds]))
                #expect(ladder == c["child"]!.object!["ladder"]!.object)
            } else {
                #expect(receipt.outcome == .applied)
                #expect(ladder?["step"] == .int(to))
                #expect(ladder?["confirmedAt"] == .string("2026-12-18"))
                #expect(ladder?["chart"] == .object(JSONObject(["id": .string("test-chart"), "version": .int(1)])))
            }
        }
    }

    @Test func aLoweringSavesAtOnceAndKeepsItsChart() async throws {
        let (_, runner, shelves) = await Self.world([Self.kid(Self.child(Self.confirmed(3)))])
        let receipt = try await runner.run(ChildSetLadder.self, .init(childId: "c1", step: 1), ctx: World.ctx())
        #expect(receipt.outcome == .applied)
        let ladder = try #require(await Self.stored(shelves)?["ladder"]?.object)
        #expect(ladder["step"] == .int(1))
        #expect(ladder["confirmedAt"] == .string("2026-12-01"))
        #expect(ladder["by"] == .string("dietitian"))
        _ = try await runner.run(ChildSetLadder.self, .init(childId: "c1", step: 0), ctx: World.ctx())
        #expect(await Self.stored(shelves)?["ladder"] == nil)
    }

    @Test func aStepWithNoChartCannotAct() async throws {
        let (_, runner, shelves) = await Self.world([Self.kid(Self.child(Self.confirmed(2)))])
        let receipt = try await runner.run(ChildSetLadder.self, .init(childId: "c1", step: 4, by: .doctor), ctx: World.ctx())
        #expect(receipt.outcome == .applied)
        let ladder = try #require(await Self.stored(shelves)?["ladder"]?.object)
        #expect(ladder["step"] == .int(4))
        #expect(ladder["chart"] == nil && ladder["confirmedAt"] == nil)
    }

    @Test func everyKeyThisBuildDoesNotKnowIsKept() async throws {
        var ladder = Self.confirmed(2)
        ladder["later"] = .string("kept")
        let body = Self.child(ladder, extra: [("future", .int(7))])
        let (_, runner, shelves) = await Self.world([Self.kid(body)])
        _ = try await runner.run(
            ChildSave.self,
            .init(
                childId: "c1", details: ChildDetails(dislikes: "Peas"),
                clinical: ChildClinical(allergies: [.init(name: "milk", kind: "ige")])), ctx: World.ctx())
        _ = try await runner.run(ChildSetLadder.self, .init(childId: "c1", step: 1), ctx: World.ctx())
        let after = try #require(await Self.stored(shelves))
        #expect(after["future"] == .int(7))
        #expect(after["ladder"]?.object?["later"] == .string("kept"))
        #expect(after["dislikes"] == .string("Peas"))
        #expect(after["allergies"] == .array([.object(JSONObject(["name": .string("milk"), "kind": .string("ige")]))]))
    }

    @Test func whatIsKnownOfAChildsMilkIsStoredAsTheFrozenAppReadsIt() async throws {
        let (_, runner, shelves) = await Self.world([Self.kid(Self.child(Self.confirmed(1)))])
        let clinical = ChildClinical(
            allergies: [.init(name: "milk", kind: "non_ige", aliases: ["casein", " whey "]), .init(name: "Egg", kind: "unknown")],
            mainMilk: .init(kind: "formula", formula: "Nutramigen", ml: 600), supplements: ["Vitamin D drops"])
        #expect(try await runner.run(ChildSave.self, .init(childId: "c1", details: .init(notes: "Seen in May"), clinical: clinical), ctx: World.ctx()).outcome == .applied)
        let body = try #require(await Self.stored(shelves))
        let child = try #require(Dependent.read(.object(body)))
        #expect(child.allergies == [ChildAllergyEntry(name: "milk", kind: .nonIge, aliases: ["casein", "whey"]), ChildAllergyEntry(name: "Egg", kind: .unknown)])
        #expect(child.mainMilk?.kind == .formula && child.mainMilk?.formula == "Nutramigen" && child.mainMilk?.ml == 600)
        #expect(child.supplements == ["Vitamin D drops"] && child.notes == "Seen in May")
        _ = try await runner.run(ChildSave.self, .init(childId: "c1", details: .init(notes: ""), clinical: .init(mainMilk: .init(kind: "unset"), supplements: [])), ctx: World.ctx())
        let cleared = try #require(await Self.stored(shelves))
        #expect(cleared["mainMilk"] == nil && cleared["supplements"] == nil && cleared["notes"] == nil)
    }

    @Test func theCoachCanNeverSetWhatKeepsAChildSafe() async throws {
        let props = Set(ChildDraft.schema.json.object!["properties"]!.object!.keys)
        #expect(props == ["childId", "name", "born", "texture", "dislikes", "notes", "snacks", "eats"])
        for a in [ChildSave.self, ChildSetLadder.self] as [any Action.Type] {
            #expect(!a.entryPoints.contains(.coach), "\(a.id)")
            #expect(a.policy == .uiOnly, "\(a.id)")
        }
        let body = Self.child(Self.confirmed(1))
        let (j, runner, shelves) = await Self.world([Self.kid(body)])
        for input in [
            #"{"childId":"c1","ladder":{"step":3}}"#, #"{"childId":"c1","allergies":[]}"#, #"{"childId":"c1","bakedMilk":true}"#,
        ] {
            let receipt = try await runner.run(tool: "child.draft", input: Data(input.utf8), ctx: World.ctx(), confirmed: true)
            #expect(receipt.outcome == .refused([.clinical]), "\(input)")
        }
        for (tool, input) in [
            ("child.setLadder", #"{"childId":"c1","step":3}"#),
            ("child.save", #"{"childId":"c1","details":{},"clinical":{"bakedMilk":"yes"}}"#),
        ] {
            let receipt = try await runner.run(tool: tool, input: Data(input.utf8), ctx: World.ctx(via: .coach), confirmed: true)
            #expect(receipt.outcome == .refused([.shape]), "\(tool)")
        }
        #expect(await Self.stored(shelves) == body)
        #expect(await j.written.isEmpty)
    }

    @Test func whatTheCoachChangesOfAChildIsTakenBackWhole() async throws {
        let body = Self.child(Self.confirmed(2), extra: [("future", .int(7))])
        let (_, runner, shelves) = await Self.world([Self.kid(body)])
        let ctx = World.ctx(via: .coach)
        let made = try await runner.run(ChildDraft.self, .init(ChildDetails(name: "Ali", born: "2024-05-01", texture: "soft")), ctx: ctx)
        #expect(made.outcome == .applied)
        #expect(await shelves.read(.dependents).count == 2)
        #expect(try await runner.undo(try #require(made.undo), ctx: ctx).outcome == .applied)
        #expect(await shelves.read(.dependents).map(\.id) == ["c1"])

        let peas = try await runner.run(ChildDraft.self, .init(childId: "c1", ChildDetails(dislikes: "Peas")), ctx: ctx)
        #expect(await Self.stored(shelves)?["dislikes"] == .string("Peas"))
        #expect(await Self.stored(shelves)?["ladder"] == body["ladder"])
        #expect(try await runner.undo(try #require(peas.undo), ctx: ctx).outcome == .applied)
        #expect(await Self.stored(shelves) == body)

        #expect(try await runner.run(ChildRemove.self, .init(childId: "c1"), ctx: ctx).outcome == .needsConfirm)
        let gone = try await runner.run(ChildRemove.self, .init(childId: "c1"), ctx: ctx, confirmed: true)
        #expect(await shelves.read(.dependents).isEmpty)
        #expect(try await runner.undo(try #require(gone.undo), ctx: ctx).outcome == .applied)
        #expect(await Self.stored(shelves) == body)
    }

    @Test func fourChildrenAtMost() async throws {
        let docs = (1...4).map { Self.kid(Self.child(), id: "c\($0)") }
        let (_, runner, _) = await Self.world(docs)
        let receipt = try await runner.run(
            ChildSave.self, .init(details: ChildDetails(name: "Five", born: "2025-01-01")), ctx: World.ctx())
        #expect(receipt.outcome == .refused([.bounds]))
    }

    @Test func aHouseholdLadderChangeNeverQueuesOffline() async throws {
        let (_, runner, shelves) = await Self.world(
            [Self.kid(Self.child(Self.confirmed(3)), rev: 4)], home: .household(hid: "h", members: [World.person, "p"]))
        await shelves.setReached(false)
        let receipt = try await runner.run(ChildSetLadder.self, .init(childId: "c1", step: 1), ctx: World.ctx())
        #expect(receipt.outcome == .refused([.notReached]))
        #expect(await Self.stored(shelves)?["ladder"]?.object?["step"] == .int(3))
    }

    static func meal(_ name: String, children: [String], childOnly: Bool = false) -> JSONValue {
        var o = JSONObject([
            "slot": .string("dinner"), "time": .string("19:00"), "name": .string(name), "servings": .int(2),
            "per": .object(JSONObject(["kcal": .int(600), "proteinG": .int(40), "carbG": .int(50), "fatG": .int(22), "fibreG": .int(8)])),
            "minutes": .int(30),
            "ingredients": .array([.object(JSONObject(["name": .string("salmon"), "amount": .int(300), "unit": .string("g")]))]),
            "steps": .array([.string("Heat the oven."), .string("Roast."), .string("Serve.")]),
        ])
        if !children.isEmpty { o["children"] = .object(JSONObject(entries: children.map { ($0, .double(0.5)) })) }
        if childOnly { o["childOnly"] = .bool(true) }
        return .object(o)
    }

    @Test func takingAChildOffMealsKeepsTheGrownUpsDinner() async throws {
        let plan = JSONObject([
            "v": .int(1), "weekStart": .string("2026-12-07"), "kcal": .int(2200),
            "days": .array([
                .object(JSONObject(["day": .string("2026-12-08"), "meals": .array([Self.meal("Dish C", children: ["c1", "c2"])])])),
                .object(JSONObject(["day": .string("2026-12-09"), "meals": .array([Self.meal("Dish B", children: ["c1"], childOnly: true)])])),
                .object(JSONObject(["day": .string("2026-12-10"), "meals": .array([Self.meal("Dish A", children: ["c1"])])])),
            ]),
            "at": .int(5), "later": .string("kept"),
        ])
        #expect(MealPlan.read(.object(plan)) != nil)
        let (_, runner, shelves) = await Self.world([
            Self.kid(Self.child()), ShelfDoc(shelf: .mealPlans, id: "p1", body: plan, createdAtMs: 1),
        ])
        let off = ["2026-12-08", "2026-12-09"].enumerated().map { i, day in
            PlannedMealRef(week: "2026-12-07", day: day, slot: .dinner, name: i == 0 ? "Dish C" : "Dish B").id
        }
        let receipt = try await runner.run(ChildOffMeals.self, .init(childId: "c1", planId: "p1", meals: off), ctx: World.ctx())
        #expect(receipt.outcome == .applied)
        let after = try #require(await shelves.read(.mealPlans).first?.body)
        let read = try #require(MealPlan.read(.object(after)))
        #expect(read.days.map(\.day) == ["2026-12-08", "2026-12-10"])
        #expect(read.days[0].meals[0].children.map(\.id) == ["c2"])
        #expect(read.days[1].meals[0].children.map(\.id) == ["c1"])
        #expect(after["at"] == .int(5) && after["later"] == .string("kept"))
        #expect(try await runner.undo(try #require(receipt.undo), ctx: World.ctx()).outcome == .applied)
        #expect(await shelves.read(.mealPlans).first?.body == plan)
    }

    static let together = ShelfHome.household(hid: "h1", members: [World.person, "uid-2"])

    @Test func aHeldLoweringSavedLaterLowersAndKeepsTheChartButNeverRaises() async throws {
        let (_, runner, shelves) = await Self.world([Self.kid(Self.child(Self.confirmed(3)), rev: 4)], home: Self.together)
        let saved = try await runner.run(
            ChildSetLadder.self, .init(childId: "c1", step: 1, lowerOnly: true), ctx: World.ctx(), confirmed: true)
        #expect(saved.outcome == .applied)
        let ladder = try #require(await Self.stored(shelves)?["ladder"]?.object)
        #expect(ladder["step"] == .int(1))
        #expect(ladder["chart"] == Self.confirmed(3)["chart"] && ladder["confirmedAt"] == Self.confirmed(3)["confirmedAt"])
        let raise = try await runner.run(
            ChildSetLadder.self, .init(childId: "c1", step: 2, lowerOnly: true), ctx: World.ctx(), confirmed: true)
        #expect(raise.outcome == .applied)
        #expect(await Self.stored(shelves)?["ladder"]?.object == ladder)
    }

    @Test func aHeldLoweringActsOnThisPhoneUntilTheSavedStepHoldsIt() throws {
        let child = try #require(Dependent.read(.object(Self.child(Self.confirmed(3)))))
        var held = HeldLowerings().holding(HeldLowering(hid: "h1", childId: "c1", step: 2))
        held = held.holding(HeldLowering(hid: "h1", childId: "c1", step: 1)).holding(HeldLowering(hid: "h1", childId: "c1", step: 2))
        #expect(held.held == [HeldLowering(hid: "h1", childId: "c1", step: 1)])
        let acting = held.applied(to: child, id: "c1", in: Self.together)
        #expect(acting.ladder?.step == 1)
        #expect(acting.ladder?.chart == child.ladder?.chart && acting.ladder?.confirmedAt == child.ladder?.confirmedAt)
        #expect(held.applied(to: child, id: "c1", in: .own(uid: World.person)) == child)
        #expect(held.applied(to: child, id: "c1", in: .household(hid: "h2", members: [])) == child)
        let off = HeldLowerings().holding(HeldLowering(hid: "h1", childId: "c1", step: 0))
        #expect(off.applied(to: child, id: "c1", in: Self.together).ladder == nil)
        var lower = child
        lower.ladder?.step = 1
        #expect(held.applied(to: lower, id: "c1", in: Self.together) == lower)
        #expect(held.settled(by: [("c1", child)], in: Self.together) == held)
        #expect(held.settled(by: [("c1", lower)], in: Self.together).isEmpty)
        #expect(held.settled(by: [], in: Self.together).isEmpty)
        #expect(held.settled(by: [], in: .household(hid: "h2", members: [])) == held)
        #expect(held.owed(in: Self.together).count == 1 && held.owed(in: .own(uid: World.person)).isEmpty)
    }

    @Test func takingAChildOffMealsOfflineInAHouseholdIsRefusedAsNotReached() async throws {
        let plan = JSONObject([
            "v": .int(1), "weekStart": .string("2026-12-07"), "kcal": .int(2200),
            "days": .array([.object(JSONObject(["day": .string("2026-12-08"), "meals": .array([Self.meal("Dish C", children: ["c1"])])]))]),
            "at": .int(5),
        ])
        let (_, runner, shelves) = await Self.world(
            [Self.kid(Self.child(), rev: 1), ShelfDoc(shelf: .mealPlans, id: "p1", body: plan, rev: 2, createdAtMs: 1)], home: Self.together)
        await shelves.setReached(false)
        let id = PlannedMealRef(week: "2026-12-07", day: "2026-12-08", slot: .dinner, name: "Dish C").id
        let receipt = try await runner.run(ChildOffMeals.self, .init(childId: "c1", planId: "p1", meals: [id]), ctx: World.ctx())
        #expect(receipt.outcome == .refused([.notReached]))
        #expect(await shelves.read(.mealPlans).first?.body == plan)
    }
}
