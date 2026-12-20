import Foundation
import Testing

@testable import Store

/// The household part of a backup this build makes, as the old app's backup carries it
/// (`ServiceAccountHouseholds.stored` and `BackupFile.write` in lib/ on master), and its restore under a new account.
@Suite struct HouseholdBackupTests {
    private let uid = "source-uid"
    private let destinationUid = "destination-uid"
    private let destination = try! JournalKey(Data(repeating: 9, count: 32)).sealer

    private func vectorCase() throws -> JSONObject {
        try #require(try Fixtures.cases("09-backup-files.json").first { $0.name == "format-2" })
    }

    private func vector() throws -> OpenedBackup {
        let c = try vectorCase()
        return try BackupFile.open(try c.bytes("fileB64"), recoveryKey: try RecoveryKey(c.bytes("recoveryKeyB64")))
    }

    private func record(_ hid: String, _ key: HouseholdKey, at ms: Int64? = nil) -> HouseholdRecord {
        HouseholdRecord(hid: hid, members: [uid, "partner"], createdBy: uid, keyID: key.keyID, createdAtMs: ms)
    }

    private func sealed(_ key: HouseholdKey, hid: String, _ shelf: String, _ id: String, _ body: String) -> Data {
        key.sealer.sealFile(Data(body.utf8), context: SealContext.householdDocument(hid: hid, shelf: shelf, id: id))
    }

    /// A shelf document as Firestore hands it back: keys sorted, with the stamps and ticks the backup leaves out.
    private func raw(_ id: String, rev: StoredValue?, sealed: Data?, createdAt: StoredValue?) -> StoredDocument {
        var data: StoredFields = []
        if let createdAt { data.append(("createdAt", createdAt)) }
        if let rev { data.append(("rev", rev)) }
        if let sealed { data.append(("sealed", .bytes(sealed))) }
        data.append(("ticks", .bytes(Data([1, 2, 3]))))
        data.append(("updatedAt", .timestamp(seconds: 1_767_400_000, nanoseconds: 0)))
        return StoredDocument(id: id, data: data)
    }

    @Test func shelvesAreCarriedAsTheOldAppStoresThem() throws {
        let key = HouseholdKey.generate()
        let journal = JournalKey.generate()
        let opened = HouseholdOpened(record: record("h1", key), key: key)
        let item = sealed(key, hid: "h1", "kitchenItems", "a", #"{"name":"Rice"}"#)
        let summary = Data([7, 7, 7])
        let b = HouseholdBackup.stored(
            opened, wrapped: key.wrap(for: journal, hid: "h1", uid: uid), summary: summary,
            shelves: [
                .kitchenItems: [
                    raw("a", rev: .int(3), sealed: item, createdAt: .timestamp(seconds: 1_767_323_045, nanoseconds: 123_456_789)),
                    raw("no-rev", rev: nil, sealed: item, createdAt: nil),
                    raw("double-rev", rev: .double(1), sealed: item, createdAt: nil),
                    raw("no-sealed", rev: .int(1), sealed: nil, createdAt: nil),
                ],
                .settings: [raw("food", rev: .int(1), sealed: Data([1]), createdAt: .string("not a time"))],
            ])
        #expect(b.hid == "h1" && b.keyID == key.keyID && b.summary == summary)
        #expect(b.shelves.map(\.name) == ["kitchenItems", "mealPlans", "dependents", "batches", "settings"])
        let kept = try #require(b.shelves.first?.documents)
        #expect(kept.map(\.id) == ["a"])
        #expect(kept[0].data.map(\.key) == ["rev", "sealed", "createdAt"])
        #expect(kept[0]["createdAt"] == .timestamp(seconds: 1_767_323_045, nanoseconds: 123_456_000))
        #expect(b.shelves.last?.documents.first?.data.map(\.key) == ["rev", "sealed"])
        #expect(b.documentCount == 2)

        // The body as Dart's jsonEncode writes `stored`'s map: every shelf named, empty ones too.
        let body = try #require(try JSON.decode(BackupFile.payload(collections: [], households: [b])).object)
        let h = try #require(body["households"]?.array?.first?.object)
        #expect(h.map(\.0) == ["hid", "keyID", "wrapped", "summary", "collections"])
        #expect(h["collections"]?.object?.map(\.0) == ["kitchenItems", "mealPlans", "dependents", "batches", "settings"])
    }

    @Test func backedUpIsTheResolvedHouseholdThenTheOneItMovedFrom() async throws {
        let journal = JournalKey.generate()
        let oldKey = HouseholdKey.generate()
        let freshKey = HouseholdKey.generate()
        let fresh = HouseholdIDs.moved(journalKey: journal, oldHid: "old")
        let records = [record("old", oldKey, at: 2), record(fresh, freshKey, at: 1)]
        var wraps = ["old": oldKey.wrap(for: journal, hid: "old", uid: uid), fresh: freshKey.wrap(for: journal, hid: fresh, uid: uid)]
        func backedUp() async -> [String] {
            let w = wraps
            return await HouseholdResolve.backedUp(records, uid: uid, journalKey: journal) { w[$0] }.map(\.opened.hid)
        }
        #expect(await backedUp() == [fresh, "old"])
        let both = await HouseholdResolve.backedUp(records, uid: uid, journalKey: journal) { wraps[$0] }
        #expect(both.map(\.wrapped) == [wraps[fresh]!, wraps["old"]!])

        wraps["old"] = nil
        #expect(await backedUp() == [fresh])
        wraps["old"] = Data(repeating: 0, count: 61)
        #expect(await backedUp() == [fresh])
        wraps = ["old": oldKey.wrap(for: journal, hid: "old", uid: uid)]
        #expect(await backedUp() == [])

        // No move: the newest only, opened only with its own key id.
        let newest = HouseholdKey.generate()
        let two = [record("a", oldKey, at: 1), record("b", newest, at: 5)]
        let w2 = ["a": oldKey.wrap(for: journal, hid: "a", uid: uid), "b": newest.wrap(for: journal, hid: "b", uid: uid)]
        #expect(await HouseholdResolve.backedUp(two, uid: uid, journalKey: journal) { w2[$0] }.map(\.opened.hid) == ["b"])
        var wrongID = two
        wrongID[1].keyID = oldKey.keyID
        #expect(await HouseholdResolve.backedUp(wrongID, uid: uid, journalKey: journal) { w2[$0] }.isEmpty)
        #expect(await HouseholdResolve.resolve(two, uid: uid, journalKey: journal) { w2[$0] }.opened(hid: "b"))
    }

    /// The Dart-made file's household, read back from the server as this build reads it and written into a file of
    /// this build's: the file restores exactly as the old app's own does.
    @Test func aRoundTripRestoresAsTheOldAppsFileDoes() throws {
        let dart = try vector()
        let h = try #require(dart.households.first)
        let key = try HouseholdKey(try #require(try vectorCase()["households"]?.array?.first?.object).bytes("householdKeyB64"))
        let opened = HouseholdOpened(record: record(h.hid, key), key: key)
        let food = sealed(key, hid: h.hid, "settings", "food", #"{"v":1,"buying":"few"}"#)
        var shelves: [HouseholdShelfName: [StoredDocument]] = [:]
        for shelf in h.shelves {
            shelves[HouseholdShelfName(rawValue: shelf.name)!] = shelf.documents.map {
                raw($0.id, rev: $0["rev"], sealed: $0["sealed"]?.bytes, createdAt: $0["createdAt"])
            }
        }
        shelves[.settings] = [raw("food", rev: .int(1), sealed: food, createdAt: .timestamp(seconds: 1_767_323_045, nanoseconds: 0))]
        let mine = HouseholdBackup.stored(opened, wrapped: h.wrapped, summary: h.summary, shelves: shelves)

        let file = BackupFile.write(
            uid: dart.header.uid, journalKey: dart.journalKey, wrapped: dart.header.wrapped, collections: dart.collections,
            households: [mine], createdAtMs: dart.header.createdAtMs)
        let back = try BackupFile.open(file, recoveryKey: try RecoveryKey(try vectorCase().bytes("recoveryKeyB64")))
        #expect(back.households == [mine])
        for shelf in h.shelves {
            let ours = try #require(back.households.first?.shelves.first { $0.name == shelf.name }?.documents)
            #expect(ours.map(\.id) == shelf.documents.map(\.id))
            for (a, b) in zip(ours, shelf.documents) {
                #expect(Set(a.data.map(\.key)) == Set(b.data.map(\.key)))
                for (k, v) in b.data { #expect(a[k] == v, "\(shelf.name)/\(a.id).\(k)") }
            }
        }

        let theirs = BackupRestore.plan(dart, destinationUid: destinationUid, destination: destination)
        let ours = BackupRestore.plan(back, destinationUid: destinationUid, destination: destination)
        #expect(ours.skipped == theirs.skipped && ours.trimmed == theirs.trimmed)
        #expect(ours.writes.map { "\($0.collection)/\($0.id)" } == theirs.writes.map { "\($0.collection)/\($0.id)" })
        for (a, b) in zip(ours.writes, theirs.writes) {
            #expect(a.fields.map(\.key) == b.fields.map(\.key))
            for (k, v) in b.fields where k != "sealed" { #expect(a.fields.first { $0.key == k }?.value == v) }
            #expect(try plaintext(a) == plaintext(b), "\(a.collection)/\(a.id)")
        }
        // Nothing lands under households/, and the household's settings stay with it.
        #expect(ours.writes.allSatisfy { !$0.collection.hasPrefix("households") })
        #expect(ours.writes.filter { $0.collection == "kitchenItems" }.count == 1)
        for w in ours.writes {
            #expect(try !plaintext(w).contains("buying"))
        }
    }

    private func plaintext(_ w: RestoreWrite) throws -> String {
        let sealed = try #require(w.fields.first { $0.key == "sealed" }?.value.bytes)
        let context = SealContext.document(w.collection, w.id)
        if let bytes = try? destination.openFile(sealed, context: context) { return String(decoding: bytes, as: UTF8.self) }
        return String(decoding: JSON.encode(try destination.openFields(sealed, context: context)), as: UTF8.self)
    }
}

extension HouseholdStanding {
    fileprivate func opened(hid: String) -> Bool { if case .open(let o) = self { o.hid == hid } else { false } }
}
