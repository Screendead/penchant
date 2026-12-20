import Foundation
import Testing

@testable import Store

/// Known-answer set 39 (test/known_answers_household_test.dart on master): the bring-in's item key and the
/// `settings/broughtIn` ledger, which decide what a member's kitchen brings into a household and what it never
/// brings back.
@Suite struct HouseholdDoorTests {
    @Test func kitchenItemKeysMatchTheDart() throws {
        for c in try Fixtures.cases("39-household-ids.json") where c["part"] == .string("kitchenItemKey") {
            let unit = c["unit"]?.string.flatMap(KitchenUnit.init(rawValue:))
            let name = try c.text("name")
            let key = try c.text("key")
            let item = KitchenItem(
                name: name, place: .cupboard, amount: unit == nil ? nil : 1, unit: unit, opened: false, useBy: nil, atMs: 0,
                via: .coach)
            #expect(item.bringInKey == key, "\(name)")
        }
    }

    @Test func theLedgerReadsAddsAndFiltersAsTheDart() throws {
        var ledger = HouseholdBroughtIn(members: [])
        var seen = 0
        for c in try Fixtures.cases("39-household-ids.json") {
            switch c["part"]?.string {
            case "ledgerRead":
                #expect(HouseholdBroughtIn.read(c["json"]?.object).members == (c["members"]?.array ?? []).compactMap(\.string))
            case "ledgerAdd":
                let uid = try c.text("add")
                ledger = ledger.adding(uid)
                #expect(ledger.json == c["stored"]?.object, "adding \(uid)")
            case "ledgerAddAgain":
                let uid = try c.text("add")
                #expect(ledger.adding(uid).json == c["stored"]?.object)
            case "ledgerOnlyOf":
                let had = HouseholdBroughtIn(members: (c["members"]?.array ?? []).compactMap(\.string))
                #expect(had.onlyOf((c["of"]?.array ?? []).compactMap(\.string)).json == c["stored"]?.object)
            case "copiedId":
                let (shelf, id, copied) = (try c.text("shelf"), try c.text("id"), try c.text("copied"))
                #expect(HouseholdIDs.copied(shelf: shelf, id: id) == copied)
            case "broughtInId":
                let (uid, shelf, source, id) = (try c.text("uid"), try c.text("shelf"), try c.text("sourceId"), try c.text("id"))
                #expect(HouseholdIDs.broughtIn(uid: uid, shelf: shelf, sourceID: source) == id)
            default: continue
            }
            seen += 1
        }
        #expect(seen > 20)
    }

    @Test func leavingTakesOnlyTheLeaverOff() {
        #expect(HouseholdBroughtIn(members: ["a", "b"]).removing("a").members == ["b"])
        #expect(HouseholdBroughtIn(members: ["b"]).removing("a").members == ["b"])
    }
}
