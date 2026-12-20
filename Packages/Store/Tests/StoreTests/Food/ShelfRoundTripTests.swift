import Foundation
import Testing

@testable import Store

// The frozen app's recorded shelf documents (known-answer set 13): each opens at its own path, its plaintext reads
// as the `ShelfDoc.body` the Swift writer rewrites, and that body written back unchanged is the Dart's bytes, so a
// rewrite that changes one key leaves every other key, its order and its number form as the frozen app wrote them.
@Suite struct ShelfRoundTripTests {
    static let shelves = ["kitchenItems", "dependents", "mealPlans", "settings"]

    static func shelfCases() throws -> [JSONObject] {
        try Fixtures.cases("13-more-stored-documents.json").filter { c in
            shelves.contains { c.name == "\($0)-sealed" || c.name == "\($0)-ticks" || c.name.hasPrefix("households/household-1/\($0)-") }
        }
    }

    @Test func everyFrozenShelfDocumentRewritesToTheSameBytes() throws {
        let cases = try Self.shelfCases()
        #expect(cases.count == 9)
        for c in cases {
            let sealer = try Sealer(key: try c.bytes("keyB64"))
            let plaintext = try sealer.openFile(try c.bytes("envelopeB64"), context: try c.text("context"))
            #expect(plaintext == (try c.bytes("payloadB64")), "\(c.name)")
            let body = try #require(try JSON.decode(plaintext).object, "\(c.name)")
            #expect(JSON.encode(body) == plaintext, "\(c.name) changes when written back")
            let again = sealer.sealFile(JSON.encode(body), context: try c.text("context"))
            #expect(try sealer.openFile(again, context: try c.text("context")) == plaintext)
        }
    }

    @Test func aKeyThisBuildDoesNotKnowSurvivesAOneKeyChange() throws {
        let c = try #require(try Self.shelfCases().first { $0.name == "households/household-1/kitchenItems-sealed" })
        var body = try #require(try JSON.decode(try c.bytes("payloadB64")).object)
        body["later"] = .object(JSONObject(["kept": .bool(true)]))
        let keys = body.map(\.key)
        body["amount"] = .double(250)
        #expect(body.map(\.key) == keys)
        #expect(body["later"] == .object(JSONObject(["kept": .bool(true)])))
        #expect(KitchenItem.read(body)?.amount == 250)
    }

    @Test func aTicksEnvelopeOpensOnlyAtItsPlansPath() throws {
        for c in try Self.shelfCases() where c.name.hasSuffix("-ticks") {
            let sealer = try Sealer(key: try c.bytes("keyB64"))
            let context = try c.text("context")
            #expect(context.hasSuffix("/ticks"))
            let plan = String(context.dropLast("/ticks".count))
            #expect(throws: (any Error).self) { try sealer.openFile(try c.bytes("envelopeB64"), context: plan) }
        }
    }
}
