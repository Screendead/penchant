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
            case "dayNotes":
                let n = DayNote(id: id, document: document, opened: opened)
                let model = JSONObject([
                    "id": .string(n.id), "ownerID": .string(n.ownerID), "day": .string(n.day), "createdAt": time(n.createdAt),
                    "text": .string(n.text), "triggers": .array(n.triggers.map(JSONValue.string)),
                    "followUp": n.followUp == nil ? .null : .string("present"), "locked": .bool(n.locked),
                ])
                #expect(model == parsed, "\(c.name)")
            case "urges":
                let u = Urge(id: id, document: document, opened: opened)
                let model = JSONObject([
                    "id": .string(u.id), "ownerID": .string(u.ownerID), "viceID": .string(u.viceID),
                    "createdAt": time(u.createdAt), "content": .object(u.content.content), "locked": .bool(u.locked),
                ])
                #expect(model == parsed, "\(c.name)")
            case "checkIns":
                let model = JSONObject([
                    "ownerID": document["ownerID"].map(BackupTags.encode) ?? .null,
                    "content": .object(CheckInContent(try #require(opened)).content),
                ])
                #expect(model == parsed, "\(c.name)")
            case "moods":
                let m = Mood(id: id, document: document, opened: opened)
                let model = JSONObject([
                    "id": .string(m.id), "ownerID": .string(m.ownerID), "createdAt": time(m.createdAt),
                    "content": m.content.map { .object($0.content) } ?? .null,
                ])
                #expect(model == parsed, "\(c.name)")
            default: Issue.record("\(c.name): no model for \(collection)")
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

    @Test func dayKeysAreRealDays() {
        #expect(validDayKey(.string("2026-02-28")) == "2026-02-28")
        #expect(validDayKey(.string("2028-02-29")) == "2028-02-29")
        #expect(validDayKey(.string("2026-02-30")) == nil)
        #expect(validDayKey(.string("2026-13-01")) == nil)
        #expect(validDayKey(.string("2026-1-01")) == nil)
    }

    @Test func kitchenItemTolerance() {
        let base = JSONObject(["name": .string("  Rolled   oats "), "place": .string("cupboard"), "at": .int(1)])
        #expect(KitchenItem.read(base)?.name == "Rolled oats")
        var noUnit = base
        noUnit["amount"] = .int(500)
        #expect(KitchenItem.read(noUnit)?.amount == nil)
        var badPlace = base
        badPlace["place"] = .string("garage")
        #expect(KitchenItem.read(badPlace) == nil)
        #expect(KitchenItem.read(base)?.via == .coach)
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
            let plaintext: Data
            switch try c.text("envelope") {
            case "field": plaintext = JSON.encode(try e.openFields())
            case "file": plaintext = try e.openFile()
            default: Issue.record("unknown envelope kind in \(e.name)"); continue
            }
            #expect(plaintext == (try c.bytes(c["jsonB64"] != nil ? "jsonB64" : "payloadB64")), "\(e.name)")
            // The parsed model, written back with its own encoder, against the Dart model's toJson.
            let object = try #require(try JSON.decode(plaintext).object)
            let parsed = try #require(c["parsed"]?.object)
            let shelf = path.split(separator: "/").dropLast().last.map(String.init) ?? ""
            let written: JSONObject?
            switch (shelf, field) {
            case ("weighIns", _): written = WeighIn.read(object)?.json
            case ("kitchenItems", _): written = KitchenItem.read(object)?.json
            case ("settings", _): written = HouseholdBroughtIn.read(object).json
            case (_, "ticks"): written = ShoppingTicks.read(.object(object))?.json
            case ("trainingProfiles", _): written = TrainingProfile.read(object, zone: ReaderVectors.london)?.json
            case ("coachMessages", _): written = CoachMessage.read(.object(object))?.json
            case ("summaries", _): written = HouseholdSummary.read(.object(object))?.json
            case ("meals", _): written = Meal.read(.object(object))?.json
            default:
                // Not ported yet: sessions, coach state, dependents and meal plans.
                continue
            }
            #expect(written == parsed, "\(e.name): parsed model")
            #expect(written.map(JSON.encode) == plaintext, "\(e.name): written back byte for byte")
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
