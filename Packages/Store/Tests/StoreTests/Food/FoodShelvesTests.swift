import Foundation
import Testing

@testable import Store

@Suite struct FoodShelvesTests {
    static let item = JSONObject(["v": .int(1), "name": .string("Oat milk"), "place": .string("fridge"), "at": .int(1), "via": .string("person")])

    @Test func aHouseholdChangeRaisesRevAndRefusesAStaleOne() async throws {
        let shelves = MemoryFoodShelves(home: .household(hid: "h", members: ["a", "b"]))
        try await shelves.apply([.put(.kitchenItems, id: "k1", body: Self.item, basedOn: nil, createdAtMs: 1)], action: "t")
        #expect(await shelves.read(.kitchenItems).first?.rev == 1)
        try await shelves.apply([.put(.kitchenItems, id: "k1", body: Self.item, basedOn: 1, createdAtMs: 1)], action: "t")
        #expect(await shelves.read(.kitchenItems).first?.rev == 2)
        await #expect(throws: ShelfError.conflict) {
            try await shelves.apply([.put(.kitchenItems, id: "k1", body: Self.item, basedOn: 1, createdAtMs: 1)], action: "t")
        }
    }

    @Test func aHouseholdChangeOfflineWritesNothing() async throws {
        let shelves = MemoryFoodShelves(home: .household(hid: "h", members: ["a"]))
        await shelves.setReached(false)
        await #expect(throws: ShelfError.notReached) {
            try await shelves.apply([.put(.kitchenItems, id: "k1", body: Self.item, basedOn: nil, createdAtMs: 1)], action: "t")
        }
        #expect(await shelves.read(.kitchenItems).isEmpty)
    }

    @Test func aFailedChangeLeavesEveryDocumentAsItWas() async throws {
        let shelves = MemoryFoodShelves(home: .household(hid: "h", members: ["a"]))
        try await shelves.apply([.put(.kitchenItems, id: "k1", body: Self.item, basedOn: nil, createdAtMs: 1)], action: "t")
        await #expect(throws: ShelfError.conflict) {
            try await shelves.apply(
                [
                    .put(.kitchenItems, id: "k2", body: Self.item, basedOn: nil, createdAtMs: 1),
                    .delete(.kitchenItems, id: "k1", basedOn: 9),
                ], action: "t")
        }
        #expect(await shelves.read(.kitchenItems).map(\.id) == ["k1"])
    }

    @Test func foodSpendStaysOwnAndSpansAreTheHouseholds() async throws {
        let household = ShelfHome.household(hid: "h", members: ["u", "p"])
        #expect(FoodShelf.foodSpend.path(in: household)?.collection == "foodSpend")
        #expect(!FoodShelf.foodSpend.sharedIn(household))
        let shelves = MemoryFoodShelves(home: household)
        await shelves.setReached(false)
        try await shelves.apply([.put(.foodSpend, id: "s1", body: JSONObject(), basedOn: nil, createdAtMs: 1)], action: "t")
        #expect(await shelves.read(.foodSpend).first?.rev == nil)
        #expect(FoodShelf.eveningSpans.path(in: .own(uid: "u")) == nil)
        #expect(FoodShelf.shopping.path(in: .own(uid: "u"))?.fixedID == "u")
        #expect(FoodShelf.shopping.path(in: .household(hid: "h", members: []))?.fixedID == "shopping")
    }

    @Test func aMealsIdIsStableAndHoldsNoName() {
        let a = PlannedMealRef(week: "2026-12-07", day: "2026-12-10", slot: .dinner, name: "  Salmon   Traybake ")
        let b = PlannedMealRef(week: "2026-12-07", day: "2026-12-10", slot: .dinner, name: "salmon traybake")
        #expect(a.id == b.id)
        #expect(a.id.hasPrefix("2026-12-10.dinner."))
        #expect(!a.id.contains("salmon"))
        #expect(a.id.count == "2026-12-10.dinner.".count + 8)
    }

    @Test func swiftOnlyShelvesKeepKeysALaterBuildAdds() throws {
        let extras = try JSON.decode(Data(#"{"v":1,"later":true,"meals":{"m1":{"tags":["Milk-free"],"grams":900,"new":1}}}"#.utf8))
        let read = try #require(MealExtras.read(extras))
        #expect(read["m1"]?.tags == ["Milk-free"])
        #expect(read.json["later"] == .bool(true))
        #expect(read.json["meals"]?.object?["m1"]?.object?["new"] == .int(1))
        let list = try JSON.decode(Data(#"{"v":1,"lines":[{"id":"a","name":"Bin bags","at":5}],"x":2}"#.utf8))
        #expect(ShoppingExtras.read(list)?.json["x"] == .int(2))
        #expect(DinnerSettings.read(.object(JSONObject(["minute": .int(1140)])))?.minute == 1140)
        #expect(DinnerSettings.read(.object(JSONObject(["minute": .int(1440)]))) == nil)
    }
}

@Suite struct SchemaGateTests {
    static func summary(_ json: String) throws -> HouseholdSummary {
        try #require(HouseholdSummary.read(try JSON.decode(Data(json.utf8))))
    }

    @Test func theGateStaysShutWhileAMemberIsOnTheFrozenApp() throws {
        var mine = try Self.summary(#"{"v":1,"words":1,"at":"2026-12-10"}"#)
        mine.level = 1
        let theirs = try Self.summary(#"{"v":1,"words":1,"at":"2026-12-10"}"#)
        #expect(!SchemaGate.passed(members: ["a", "b"], summaries: ["a": mine, "b": theirs]))
        #expect(!SchemaGate.passed(members: ["a", "b"], summaries: ["a": mine]))
        #expect(SchemaGate.passed(members: ["a", "b"], summaries: ["a": mine, "b": mine]))
    }

    @Test func theLevelAndTheCalendarSwitchRideInKeysTheFrozenAppIgnores() throws {
        var s = try Self.summary(#"{"v":1,"words":1,"at":"2026-12-10","later":7}"#)
        #expect(s.level == nil && !s.sharesEvenings)
        s.level = 2
        s.sharesEvenings = true
        #expect(s.stored["level"] == .int(2))
        #expect(s.stored["evenings"] == .bool(true))
        #expect(s.stored["later"] == .int(7))
        #expect(s.json["level"] == nil)
        s.sharesEvenings = false
        #expect(s.stored["evenings"] == nil)
    }
}
