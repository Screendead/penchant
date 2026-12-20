import Foundation
import Store
import Testing

@testable import Actions

// The kitchen actions over `MemoryFoodShelves`: the frozen shape kept key by key, Undo by id, the 200 cap and a
// household's change refused offline. The words are the registry's to check.

private func doc(_ id: String, _ body: JSONObject, created: Int64 = 100, rev: Int64? = nil) -> ShelfDoc {
    ShelfDoc(shelf: .kitchenItems, id: id, body: body, rev: rev, createdAtMs: created)
}

private func milk(amount: Double = 1000, place: String = "fridge") -> JSONObject {
    JSONObject([
        "v": .int(1), "name": .string("Oat milk"), "place": .string(place), "amount": .double(amount), "unit": .string("ml"),
        "at": .int(50), "via": .string("coach"),
    ])
}

private func kitchen(_ docs: [ShelfDoc], home: ShelfHome = .own(uid: World.person)) async throws
    -> (MemoryJournal, ActionRunner, MemoryFoodShelves)
{
    let (j, run) = try await World.journal()
    let shelves = MemoryFoodShelves(home: home, docs: docs)
    await j.use(shelves)
    return (j, run, shelves)
}

private func body(_ s: MemoryFoodShelves, _ id: String) async -> JSONObject? {
    await s.read(.kitchenItems).first { $0.id == id }?.body
}

private let household = ShelfHome.household(hid: "h1", members: [World.person, "uid-2"])

@Suite struct KitchenActionTests {
    @Test func takingKeepsKeysThisBuildDoesNotKnowAndUndoPutsItBack() async throws {
        var stored = milk()
        stored["fromLater"] = .string("kept")
        let (_, run, shelves) = try await kitchen([doc("k1", stored)])
        let r = try await run.run(KitchenUse.self, .init(items: [.init(itemId: "k1", amount: 250)]), ctx: World.ctx())
        #expect(r.outcome == .applied)
        #expect(r.words == "Used 250 ml of Oat milk.")
        let left = try #require(await body(shelves, "k1"))
        #expect(left["fromLater"] == .string("kept"))
        #expect(left["amount"]?.number == 750)
        #expect(left["v"] == .int(1))
        #expect(try await run.undo(try #require(r.undo), ctx: World.ctx()).outcome == .applied)
        #expect(await body(shelves, "k1") == stored)
    }

    @Test func undoOfAUseAfterAnotherTakeAddsTheAmountBack() async throws {
        let (_, run, shelves) = try await kitchen([doc("k1", milk())])
        let first = try await run.run(KitchenUse.self, .init(items: [.init(itemId: "k1", amount: 300)]), ctx: World.ctx())
        _ = try await run.run(KitchenUse.self, .init(items: [.init(itemId: "k1", amount: 200)]), ctx: World.ctx())
        #expect(try await run.undo(try #require(first.undo), ctx: World.ctx()).outcome == .applied)
        #expect(await body(shelves, "k1")?["amount"]?.number == 800)
    }

    @Test func usingAllOfItRemovesItAndUndoMakesItAgainWithItsId() async throws {
        let (_, run, shelves) = try await kitchen([doc("k1", milk(), created: 42)])
        let r = try await run.run(KitchenUse.self, .init(items: [.init(itemId: "k1")]), ctx: World.ctx())
        #expect(r.words == "Used all the Oat milk.")
        #expect(await body(shelves, "k1") == nil)
        #expect(try await run.undo(try #require(r.undo), ctx: World.ctx()).outcome == .applied)
        let back = await shelves.read(.kitchenItems).first { $0.id == "k1" }
        #expect(back?.body == milk())
        #expect(back?.createdAtMs == 42)
    }

    @Test func aMeasuredTakeFromAnItemWithNoAmountIsRefused() async throws {
        let rice = JSONObject(["v": .int(1), "name": .string("Rice"), "place": .string("cupboard"), "at": .int(1), "via": .string("person")])
        let (_, run, shelves) = try await kitchen([doc("r", rice)])
        let r = try await run.run(KitchenUse.self, .init(items: [.init(itemId: "r", amount: 100)]), ctx: World.ctx())
        #expect(r.outcome == .refused([.noAmount]))
        #expect(await body(shelves, "r") == rice)
    }

    @Test func editChangesOnlyTheGivenFieldsAndUndoRestoresTheDocument() async throws {
        var stored = milk()
        stored["fromLater"] = .int(3)
        let (_, run, shelves) = try await kitchen([doc("k1", stored)])
        var edit = KitchenEdit.Input(itemId: "k1")
        edit.place = "cupboard"
        edit.amount = .clear
        edit.unit = .clear
        edit.useBy = .set("2026-12-24")
        let r = try await run.run(KitchenEdit.self, edit, ctx: World.ctx())
        #expect(r.outcome == .applied)
        let now = try #require(await body(shelves, "k1"))
        #expect(now["place"] == .string("cupboard"))
        #expect(now["amount"] == nil && now["unit"] == nil)
        #expect(now["useBy"] == .string("2026-12-24"))
        #expect(now["fromLater"] == .int(3))
        #expect(now["via"] == .string("person"))
        #expect(try await run.undo(try #require(r.undo), ctx: World.ctx()).outcome == .applied)
        #expect(await body(shelves, "k1") == stored)
    }

    @Test func undoIsRefusedWhenTheItemChangedSince() async throws {
        let (_, run, shelves) = try await kitchen([doc("k1", milk())])
        var edit = KitchenEdit.Input(itemId: "k1")
        edit.name = "Soy milk"
        let r = try await run.run(KitchenEdit.self, edit, ctx: World.ctx())
        var again = KitchenEdit.Input(itemId: "k1")
        again.opened = true
        _ = try await run.run(KitchenEdit.self, again, ctx: World.ctx())
        #expect(try await run.undo(try #require(r.undo), ctx: World.ctx()).outcome == .refused([.changed]))
        #expect(await body(shelves, "k1")?["opened"] == .bool(true))
    }

    @Test func addTopsUpTheSameItemAndUndoTakesBothBack() async throws {
        let (_, run, shelves) = try await kitchen([doc("k1", milk(amount: 400))])
        let r = try await run.run(
            KitchenAdd.self,
            .init(items: [
                .init(name: "oat  milk", place: .fridge, amount: 1000, unit: .ml),
                .init(name: "Eggs", place: .fridge, amount: 6, unit: .item),
            ]), ctx: World.ctx(ids: Counter()))
        #expect(r.words == "Added oat milk and Eggs to the fridge.")
        let all = await shelves.read(.kitchenItems)
        #expect(all.count == 2)
        #expect(await body(shelves, "k1")?["amount"]?.number == 1400)
        #expect(try await run.undo(try #require(r.undo), ctx: World.ctx()).outcome == .applied)
        #expect(await shelves.read(.kitchenItems).map(\.id) == ["k1"])
        #expect(await body(shelves, "k1") == milk(amount: 400))
    }

    @Test func theKitchenHoldsTwoHundredItems() async throws {
        let full = (0..<200).map { n in
            doc("i\(n)", JSONObject(["v": .int(1), "name": .string("Thing \(n)"), "place": .string("cupboard"), "at": .int(1), "via": .string("person")]))
        }
        let (_, run, shelves) = try await kitchen(full)
        let r = try await run.run(KitchenAdd.self, .init(items: [.init(name: "Tea", place: .cupboard)]), ctx: World.ctx())
        #expect(r.outcome == .refused([.kitchenFull]))
        #expect(r.words == "The kitchen holds 200 items; remove some first.")
        let topUp = try await run.run(KitchenAdd.self, .init(items: [.init(name: "thing 3", place: .cupboard)]), ctx: World.ctx())
        #expect(topUp.outcome == .applied)
        #expect(await shelves.read(.kitchenItems).count == 200)
    }

    @Test func setReplacesOnePlaceAndUndoMakesTheOldItemsAgainByID() async throws {
        let peas = JSONObject(["v": .int(1), "name": .string("Peas"), "place": .string("freezer"), "at": .int(1), "via": .string("coach")])
        let (_, run, shelves) = try await kitchen([doc("k1", milk()), doc("f1", peas, created: 7)])
        let r = try await run.run(
            KitchenSet.self, .init(place: .freezer, items: [.init(name: "Ice cream"), .init(name: "Chips", amount: 1, unit: .item)]),
            ctx: World.ctx(ids: Counter()))
        #expect(r.outcome == .applied)
        #expect(r.words == "Freezer now holds Ice cream and Chips.")
        let names = await shelves.read(.kitchenItems).compactMap { $0.body["name"]?.string }
        #expect(Set(names) == ["Oat milk", "Ice cream", "Chips"])
        #expect(try await run.undo(try #require(r.undo), ctx: World.ctx()).outcome == .applied)
        let back = await shelves.read(.kitchenItems)
        #expect(Set(back.map(\.id)) == ["k1", "f1"])
        #expect(back.first { $0.id == "f1" }?.createdAtMs == 7)
    }

    @Test func removeAndItsUndo() async throws {
        let (_, run, shelves) = try await kitchen([doc("k1", milk(), created: 9)])
        let r = try await run.run(KitchenRemove.self, .init(itemIds: ["k1"]), ctx: World.ctx())
        #expect(r.words == "Removed Oat milk.")
        #expect(await shelves.read(.kitchenItems).isEmpty)
        #expect(try await run.undo(try #require(r.undo), ctx: World.ctx()).outcome == .applied)
        #expect(await shelves.read(.kitchenItems).first?.createdAtMs == 9)
    }

    @Test func aHouseholdChangeOfflineIsRefusedAndWritesNothing() async throws {
        let (_, run, shelves) = try await kitchen([doc("k1", milk(), rev: 3)], home: household)
        await shelves.setReached(false)
        let r = try await run.run(KitchenUse.self, .init(items: [.init(itemId: "k1", amount: 100)]), ctx: World.ctx())
        #expect(r.outcome == .refused([.notReached]))
        #expect(r.words == "The shared kitchen needs a connection to change. Nothing was changed.")
        #expect(await body(shelves, "k1") == milk())
    }

    @Test func aHouseholdChangeWritesOverTheRevItReadAndUndoDoesToo() async throws {
        let (_, run, shelves) = try await kitchen([doc("k1", milk(), rev: 3)], home: household)
        let r = try await run.run(KitchenUse.self, .init(items: [.init(itemId: "k1", amount: 100)]), ctx: World.ctx())
        #expect(r.outcome == .applied)
        #expect(await shelves.read(.kitchenItems).first?.rev == 4)
        #expect(try await run.undo(try #require(r.undo), ctx: World.ctx()).outcome == .applied)
        let back = await shelves.read(.kitchenItems).first
        #expect(back?.rev == 5)
        #expect(back?.body == milk())
    }

    @Test func aHouseholdSetOfAFullPlaceGoesInTransactionsOfSixteen() async throws {
        let many = (0..<20).map { n in
            doc("i\(n)", JSONObject(["v": .int(1), "name": .string("Tin \(n)"), "place": .string("cupboard"), "at": .int(1), "via": .string("person")]), rev: 1)
        }
        let (_, run, shelves) = try await kitchen(many, home: household)
        let r = try await run.run(KitchenSet.self, .init(place: .cupboard, items: [.init(name: "Rice")]), ctx: World.ctx())
        #expect(r.outcome == .applied)
        #expect(await shelves.read(.kitchenItems).count == 1)
        #expect(try await run.undo(try #require(r.undo), ctx: World.ctx()).outcome == .applied)
        #expect(await shelves.read(.kitchenItems).count == 20)
    }
}

// fixtures/known-answers/37-kitchen-take.json: taking from one item and putting a take back, made by the frozen app.

private let takeCases: [JSONObject] = {
    let url = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("fixtures/known-answers/37-kitchen-take.json")
    guard let data = try? Data(contentsOf: url), let top = try? JSON.decode(data) else { return [] }
    return (top.object?["cases"]?.array ?? []).compactMap(\.object)
}()

@Test func takeFromMatchesTheFrozenApp() throws {
    let all = takeCases.filter { $0["part"]?.string == "takeFrom" }
    #expect(all.count == 6)
    for c in all {
        let item = try #require(KitchenItem.read(c["item"]!.object!))
        let via: KitchenVia = c["via"]!.string == "person" ? .person : .coach
        let got = KitchenRules.takeFrom(item, take: c["take"]?.number, atMs: c["at"]!.int!, via: via)
        #expect(got?.json == c["result"]?.object, "\(c["name"]!.string!)")
    }
}

@Test func putBackMatchesTheFrozenApp() throws {
    let all = takeCases.filter { $0["part"]?.string == "putBack" }
    #expect(all.count == 6)
    for c in all {
        let before = try #require(KitchenItem.read(c["before"]!.object!))
        let now = c["now"]?.object.flatMap(KitchenItem.read)
        let got = KitchenRules.putBack(now, before: before, amount: c["amount"]!.number!, atMs: c["at"]!.int!)
        #expect(got?.json == c["result"]?.object, "\(c["name"]!.string!)")
    }
}
