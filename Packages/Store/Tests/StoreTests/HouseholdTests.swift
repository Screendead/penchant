import Foundation
import Testing

@testable import Store

/// The household as the frozen app leaves it: the member's summary kept and rewritten in its shape, the food settings
/// read and kept, the right household opened. The summary and food shapes are read from the Dart
/// (lib/household/household_summary.dart, household_food.dart); only the summary has a Dart-made vector (13).
@Suite struct HouseholdTests {
    func json(_ s: String) throws -> JSONValue { try JSON.decode(Data(s.utf8)) }

    @Test func theFrozenSummaryRoundTripsAndKeepsAKeyItDoesNotKnow() throws {
        let vector = try #require(try Fixtures.cases("13-more-stored-documents.json").first { $0.name == "households/household-1/summaries-sealed" })
        let dart = try Sealer.unpadFile(try vector.bytes("paddedB64"))
        let read = try #require(HouseholdSummary.read(try JSON.decode(dart)))
        #expect(JSON.encode(read.stored) == dart)

        let withLevel = try #require(HouseholdSummary.read(try json(#"{"v":1,"name":"Member A","words":2,"at":"2026-11-02","level":2}"#)))
        #expect(JSON.encode(withLevel.stored) == Data(#"{"v":1,"name":"Member A","words":2,"at":"2026-11-02","level":2}"#.utf8))
        #expect(withLevel.sameAs(read))
    }

    func use(_ item: String, _ at: Int64) -> KitchenTaken {
        KitchenTaken(item: item, name: item, amount: nil, unit: nil, dish: nil, atMs: at)
    }

    @Test func recentUsesAreTheNewestSixteenWithinTwoDays() {
        let now: Int64 = 1_800_000_000_000
        let day: Int64 = 86_400_000
        let had = (0..<20).map { use("h\($0)", now - Int64($0) * 3_600_000) } + [use("old", now - 2 * day)]
        let out = HouseholdSummary.recentUses([use("new", now)], had, nowMs: now)
        #expect(out.count == 16)
        #expect(out.map(\.item).prefix(3) == ["new", "h0", "h1"])
        #expect(!out.map(\.item).contains("old"))
        #expect(HouseholdSummary.recentUses([], [use("edge", now - 2 * day + 1)], nowMs: now).count == 1)
    }

    @Test func aSummaryTooBigForItsEnvelopeDropsTheOldestUses() throws {
        let key = HouseholdKey.generate()
        let opened = HouseholdOpened(
            record: HouseholdRecord(hid: "h", members: ["a"], createdBy: "a", keyID: key.keyID, createdAtMs: nil), key: key)
        let long = String(repeating: "x", count: 120)
        var s = try #require(HouseholdSummary.read(try json(#"{"v":1,"words":1,"at":"2026-12-20"}"#)))
        s.uses = (0..<16).map { KitchenTaken(item: "\(long)\($0)", name: "Oats", amount: 1, unit: .g, dish: long.prefix(60).description, atMs: 1_800_000_000_000 - Int64($0)) }
        let sealed = opened.sealSummary(s, uid: "a")
        let back = try #require(opened.openSummary(sealed, uid: "a"))
        #expect(back.uses.count < 16 && !back.uses.isEmpty)
        #expect(back.uses == Array(s.uses.prefix(back.uses.count)))
        #expect(JSON.encode(back.stored).count <= HouseholdSummary.maxBytes)
    }

    @Test func foodSettingsReadAsTheDartWritesThemAndKeepTheRest() throws {
        let food = try #require(HouseholdFood.read(try json(
            #"{"v":1,"buying":"few","budget":{"amount":60.0,"currency":"GBP"},"seeded":["a","b","c"],"edited":["buying","shop"],"later":true}"#)))
        #expect(food.buying == .few)
        #expect(food.budget == FoodBudget(amount: 60, currency: "GBP"))
        #expect(food.seeded == ["a", "b"])
        #expect(food.edited == ["buying"])
        #expect(food.rest == JSONObject(["later": .bool(true)]))
        #expect(HouseholdFood.read(try json("[]")) == nil)
        #expect(HouseholdFood.read(try json(#"{"buying":"lots"}"#))?.buying == nil)
    }

    @Test func theHouseholdOpensOnlyWithThisMembersWrapAndTheRecordsKey() async throws {
        let journal = JournalKey.generate()
        let key = HouseholdKey.generate()
        let a = HouseholdRecord(hid: "first", members: ["me", "you"], createdBy: "you", keyID: key.keyID, createdAtMs: 1)
        let wraps = ["first": key.wrap(for: journal, hid: "first", uid: "me")]
        #expect(await HouseholdResolve.resolve([a], uid: "me", journalKey: journal) { wraps[$0] } == .open(HouseholdOpened(record: a, key: key)))
        #expect(await HouseholdResolve.resolve([], uid: "me", journalKey: journal) { wraps[$0] } == HouseholdStanding.none)
        #expect(await HouseholdResolve.resolve([a], uid: "me", journalKey: journal) { _ in nil } == .locked(hid: "first", reason: "no_wrap"))
        #expect(await HouseholdResolve.resolve([a], uid: "me", journalKey: JournalKey.generate()) { wraps[$0] } == .locked(hid: "first", reason: "wrap_wont_open"))
        var wrong = a
        wrong.keyID = HouseholdKey.generate().keyID
        #expect(await HouseholdResolve.resolve([wrong], uid: "me", journalKey: journal) { wraps[$0] } == .locked(hid: "first", reason: "key_mismatch"))

        let movedID = HouseholdIDs.moved(journalKey: journal, oldHid: "first")
        let fresh = HouseholdKey.generate()
        let moved = HouseholdRecord(hid: movedID, members: ["me"], createdBy: "me", keyID: fresh.keyID, createdAtMs: 0)
        let both = [movedID: fresh.wrap(for: journal, hid: movedID, uid: "me")]
        #expect(await HouseholdResolve.resolve([a, moved], uid: "me", journalKey: journal) { both[$0] } == .open(HouseholdOpened(record: moved, key: fresh)))
    }

    func plan(_ week: String, at: Int64, kcals: String) throws -> MealPlan {
        let day = #"{"day":"\#(week)","meals":[{"slot":"dinner","name":"Lentil soup","servings":2,"per":{"kcal":420.0,"proteinG":22.0,"carbG":60.0,"fatG":8.0,"fibreG":12.0},"minutes":30,"ingredients":[{"name":"red lentils","amount":150.0,"unit":"g"},{"name":"stock","amount":800.0,"unit":"ml"}],"steps":["Rinse the lentils.","Simmer them in the stock for 25 minutes.","Blend half and stir it back in."]}]}"#
        return try #require(MealPlan.read(try json(#"{"v":1,"weekStart":"\#(week)","kcal":2000,"days":[\#(day)],"at":\#(at),"kcals":\#(kcals)}"#)))
    }

    @Test func theEnergyTargetIsTheNewestPlansForThisMember() throws {
        let plans = [
            try plan("2026-12-07", at: 1, kcals: #"{"me":2100}"#),
            try plan("2026-12-14", at: 3, kcals: #"{"you":1900}"#),
            try plan("2026-12-14", at: 2, kcals: #"{"me":2400}"#),
        ]
        #expect(HouseholdSummary.planKcal(plans, uid: "me") == 2100)
        #expect(HouseholdSummary.planKcal(plans + [try plan("2026-12-14", at: 4, kcals: #"{"me":2300}"#)], uid: "me") == 2300)
        #expect(HouseholdSummary.planKcal([], uid: "me") == nil)
    }
}
