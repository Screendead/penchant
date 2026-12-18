import Foundation
import Testing

@testable import Store

@Suite struct StoredDocumentVectors {
    func time(_ t: Timestamp) -> JSONValue { .array([.int(t.seconds), .int(t.nanoseconds)]) }
    func opt(_ s: String?) -> JSONValue { s.map(JSONValue.string) ?? .null }
    func opt(_ d: Double?) -> JSONValue { d.map(JSONValue.double) ?? .null }

    /// `_viceModel` in the generator.
    func model(_ v: Habit) -> JSONObject {
        JSONObject([
            "id": .string(v.id), "name": .string(v.name), "unit": .string(v.unit.rawValue), "ownerID": .string(v.ownerID),
            "createdAt": time(v.createdAt), "archived": .bool(v.archived), "locked": .bool(v.locked),
            "category": .string(v.category.rawValue), "categoryStored": .bool(v.categoryStored),
            "unitLabel": opt(v.unitLabel), "unitSingular": opt(v.unitSingular), "costPerUnit": opt(v.costPerUnit),
            "currency": opt(v.currency), "line": v.line.map { .object($0.content) } ?? .null,
            "strength": v.strength.map { .object($0.content) } ?? .null,
        ])
    }

    /// `_activityModel` in the generator.
    func model(_ a: Entry) -> JSONObject {
        JSONObject([
            "id": .string(a.id), "viceID": .string(a.viceID), "quantity": .int(a.quantity), "amount": opt(a.amount),
            "ownerID": .string(a.ownerID), "createdAt": time(a.createdAt), "locked": .bool(a.locked),
            "content": .object(a.content.content),
        ])
    }

    @Test func storedDocuments() throws {
        for c in try Fixtures.cases("10-stored-documents.json") {
            let collection = try c.text("collection")
            let id = try c.text("id")
            let document = StoredDocument(id: id, data: try BackupTags.decode(try #require(c["stored"]?.object)))
            var opened: JSONObject?
            if c["envelopeB64"] != nil {
                let e = try EnvelopeCase(c)
                try e.check()
                #expect(e.context == SealContext.document(collection, id), "\(c.name): context")
                #expect(document["sealed"]?.bytes == e.envelope, "\(c.name): stored envelope")
                opened = DocumentContent.open(document, collection: collection, sealer: try e.sealer)
                #expect(opened != nil, "\(c.name): opens")
                #expect(opened.map(JSON.encode) == (try c.bytes("jsonB64")), "\(c.name): sealed JSON written back")
            }
            let parsed = try #require(c["parsed"]?.object)
            switch collection {
            case "vices": #expect(model(Habit(id: id, document: document, opened: opened)) == parsed, "\(c.name)")
            case "activities": #expect(model(Entry(id: id, document: document, opened: opened)) == parsed, "\(c.name)")
            // Day notes, urges, check-ins and moods: envelopes proven above; their models are not ported yet.
            default: continue
            }
        }
    }

    @Test func lockedWhenTheEnvelopeWillNotOpen() throws {
        let c = try #require(try Fixtures.cases("10-stored-documents.json").first { $0.name == "vices-stored" })
        let document = StoredDocument(id: "generated-1", data: try BackupTags.decode(try #require(c["stored"]?.object)))
        let wrong = try Sealer(key: Data(repeating: 7, count: 32))
        let opened = DocumentContent.open(document, collection: "vices", sealer: wrong)
        #expect(opened == nil)
        let habit = Habit(id: "generated-1", document: document, opened: opened)
        #expect(habit.locked && habit.name == Habit.lockedName && habit.categoryStored)
    }

    @Test func unknownKeysSurvive() throws {
        var fields = JSONObject(["name": .string("Tea"), "unit": .string("item"), "future": .string("kept")])
        fields["triggers"] = .array([])
        let doc = StoredDocument(id: "x", data: [("sealed", .bytes(Data())), ("ownerID", .string("u"))])
        #expect(Habit(id: "x", document: doc, opened: fields).rest == JSONObject(["future": .string("kept"), "triggers": .array([])]))
        #expect(Entry(id: "x", document: doc, opened: fields).content.rest == JSONObject(["name": .string("Tea"), "unit": .string("item"), "future": .string("kept")]))
    }

    @Test func readIntMatchesDart() {
        let cases: [(JSONValue?, Int64)] = [
            (.int(3), 3), (.double(2.0), 2), (.double(2.5), 3), (.double(-2.5), -3), (.string(" 3 "), 3),
            (.string("1e2"), 100), (.string("0x10"), 16), (.string("x"), 0), (.double(.infinity), 0), (nil, 0),
            (.bool(true), 0),
        ]
        for (v, n) in cases { #expect(Read.int(v) == n, "\(String(describing: v))") }
    }

    /// Vector 13: each envelope opens and reseals byte for byte under its context, and the stored document holds
    /// it in the field the case names.
    @Test func moreStoredDocuments() throws {
        for c in try Fixtures.cases("13-more-stored-documents.json") {
            let e = try EnvelopeCase(c)
            try e.check()
            let path = try c.text("path")
            let field = try c.text("field")
            #expect(e.context == (field == "ticks" ? SealContext.ticks(ofPath: path) : path), "\(e.name): context")
            let stored = try BackupTags.decode(try #require(c["stored"]?.object))
            let doc = StoredDocument(id: String(path.split(separator: "/").last!), data: stored)
            #expect(doc[field]?.bytes == e.envelope, "\(e.name): stored in \(field)")
            switch try c.text("envelope") {
            case "field": #expect(JSON.encode(try e.openFields()) == (try c.bytes("jsonB64")), "\(e.name)")
            case "file": #expect(try e.openFile() == c.bytes("payloadB64"), "\(e.name)")
            default: Issue.record("unknown envelope kind in \(e.name)")
            }
        }
    }

    /// Vector 12: the device files read once at cutover.
    @Test func deviceFiles() throws {
        for c in try Fixtures.cases("12-device-files.json") {
            let e = try EnvelopeCase(c)
            try e.check()
            #expect(e.context == SealContext.deviceFile(uid: "source-uid", name: c.name), "\(e.name): context")
            let payload = try e.openFile()
            #expect(payload == (try c.bytes("payloadB64")), "\(e.name)")
            #expect(Int64(payload.count) == c["payloadLength"]?.int)
        }
    }
}
