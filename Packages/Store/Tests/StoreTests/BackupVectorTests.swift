import CryptoKit
import Foundation
import Testing

@testable import Store

@Suite struct BackupVectors {
    @Test func backupFiles() throws {
        for c in try Fixtures.cases("09-backup-files.json") {
            let file = try c.bytes("fileB64")
            let recovery = try RecoveryKey(c.bytes("recoveryKeyB64"))
            if let failureName = c["failure"]?.string {
                let expected = try #require(BackupFailure(rawValue: failureName), "\(c.name)")
                #expect(throws: expected, "\(c.name)") { try BackupFile.open(file, recoveryKey: recovery) }
                continue
            }
            #expect(recovery.text == (try c.text("recoveryKeyText")), "\(c.name)")
            let opened = try BackupFile.open(file, recoveryKey: recovery)
            let header = try #require(c["header"]?.object)
            #expect(opened.header.createdAtMs == header["createdAtMs"]?.int)
            #expect(opened.header.uid == (try header.text("uid")))
            #expect(opened.header.keyID == (try header.text("keyID")))
            #expect(opened.header.wrapped == (try header.bytes("wrappedB64")))
            #expect(Int64(opened.header.bodyLength) == header["bodyLength"]?.int)
            #expect(opened.journalKey.bytes == (try c.bytes("journalKeyB64")))
            #expect(opened.payload == (try c.bytes("bodyPayloadB64")), "\(c.name): body plaintext")

            // The opened tree.
            let collections = try BackupFile.decodeCollections(try #require(c["collections"]?.object))
            #expect(sameCollections(opened.collections, collections), "\(c.name): collections")
            let households = try #require(c["households"]?.array).map { try household($0) }
            #expect(opened.households == households, "\(c.name): households")

            // The body as an envelope: its associated data is the prefix before it.
            let aadLength = Int(try #require(c["bodyAadLength"]?.int))
            let body = file.subdata(in: aadLength..<aadLength + opened.header.bodyLength)
            let padded = try c.bytes("bodyPaddedB64")
            #expect(try opened.journalKey.sealer.open(body, aad: file.prefix(aadLength)) == padded)
            #expect(Sealer.padFile(opened.payload) == padded)
            let nonce = try AES.GCM.Nonce(data: body.subdata(in: 1..<13))
            #expect(opened.journalKey.sealer.seal(padded, aad: file.prefix(aadLength), nonce: nonce) == body)

            // The payload written again from the tree, byte for byte.
            #expect(BackupFile.payload(collections: opened.collections, households: opened.households) == opened.payload
                || opened.version == 1, "\(c.name): payload written back")

            // Format 2 is the only one written: the whole file again from its parts and the recorded nonce.
            if opened.version == 2 {
                let again = BackupFile.write(
                    uid: opened.header.uid, journalKey: opened.journalKey, wrapped: opened.header.wrapped,
                    collections: opened.collections, households: opened.households,
                    createdAtMs: opened.header.createdAtMs, nonce: nonce)
                #expect(again == file, "\(c.name): written byte for byte")
            } else {
                #expect(opened.households.isEmpty)
                #expect(file[8] == 1)
            }
        }
    }

    func household(_ value: JSONValue) throws -> HouseholdBackup {
        let h = try #require(value.object)
        let key = try HouseholdKey(h.bytes("householdKeyB64"))
        let keyID = try h.text("keyID")
        #expect(key.keyID == keyID)
        return HouseholdBackup(
            hid: try h.text("hid"), keyID: keyID, wrapped: try h.bytes("wrappedB64"),
            summary: h["summaryB64"]?.string.flatMap { Data(base64Encoded: $0) },
            shelves: try BackupFile.decodeCollections(try #require(h["collections"]?.object)))
    }

    /// A file this app writes, with a collection the old app does not know, still restores in the old app: its
    /// decoder reads only `collections` and `households` (`lib/backup/backup_file.dart` on master, lines 350-362),
    /// and with `more` set aside the body is the old app's own, byte for byte.
    @Test func moreTravelsBesideWhatTheOldAppReads() throws {
        let c = try #require(try Fixtures.cases("09-backup-files.json").first { $0.name == "format-2" })
        let recovery = try RecoveryKey(c.bytes("recoveryKeyB64"))
        let vector = try BackupFile.open(try c.bytes("fileB64"), recoveryKey: recovery)
        let dayState = StoredDocument(
            id: "source-uid_2026-01-02",
            data: [("ownerID", .string("source-uid")), ("sealed", .bytes(Data(repeating: 7, count: 40)))])
        let all = vector.collections + [(name: "dayStates", documents: [dayState]), (name: "coachPhotos", documents: [dayState])]
        let (collections, more) = BackupFile.split(all)
        #expect(collections.map(\.name) == vector.collections.map(\.name))
        #expect(more.map(\.name) == ["dayStates"])

        let file = BackupFile.write(
            uid: vector.header.uid, journalKey: vector.journalKey, wrapped: vector.header.wrapped,
            collections: collections, households: vector.households, more: more, createdAtMs: vector.header.createdAtMs)
        let opened = try BackupFile.open(file, recoveryKey: recovery)
        #expect(opened.version == 2)
        #expect(sameCollections(opened.collections, vector.collections))
        #expect(opened.households == vector.households)
        #expect(sameCollections(opened.more, more))
        #expect(opened.collections.allSatisfy { BackupFile.oldAppCollections.contains($0.name) })

        let body = try #require(try JSON.decode(opened.payload).object)
        #expect(body.map(\.0) == ["collections", "households", "more"])
        let oldAppsView = JSONObject(entries: body.filter { $0.0 != "more" }.map { ($0.0, $0.1) })
        #expect(JSON.encode(oldAppsView) == (try c.bytes("bodyPayloadB64")))
    }

    @Test func nothingNewWritesNoMoreKey() throws {
        let c = try #require(try Fixtures.cases("09-backup-files.json").first { $0.name == "format-2" })
        let vector = try BackupFile.open(try c.bytes("fileB64"), recoveryKey: try RecoveryKey(c.bytes("recoveryKeyB64")))
        #expect(BackupFile.payload(collections: vector.collections, households: vector.households, more: []) == vector.payload)
        #expect(vector.more.isEmpty)
    }

    /// The old app's file restored under a new account and key: each document opens at its new path with the new
    /// key and holds what it held, the entry names the restored habit, and the backup's key opens none of them.
    @Test func restorePlanResealsUnderTheNewKey() throws {
        let c = try #require(try Fixtures.cases("09-backup-files.json").first { $0.name == "format-2" })
        let backup = try BackupFile.open(try c.bytes("fileB64"), recoveryKey: try RecoveryKey(c.bytes("recoveryKeyB64")))
        #expect(BackupRestore.unsupported(backup).isEmpty)

        let destination = try JournalKey(Data(repeating: 9, count: 32)).sealer
        let plan = BackupRestore.plan(backup, destinationUid: "destination-uid", destination: destination)
        let source = backup.header.uid
        let habit = try #require(plan.writes.first { $0.collection == "vices" })
        #expect(habit.id == RestoreID.of(collection: "vices", docID: "vice-1", sourceUid: source, destinationUid: "destination-uid"))
        for w in plan.writes where w.collection != "kitchenItems" {
            let old = try #require(backup.collections.first { $0.name == w.collection }?.documents.first)
            let sealed = try #require(w.fields.first { $0.key == "sealed" }?.value.bytes)
            let opened = try destination.openFields(sealed, context: SealContext.document(w.collection, w.id))
            let before = try backup.journalKey.sealer.openFields(
                try #require(old["sealed"]?.bytes), context: SealContext.document(w.collection, old.id))
            #expect(opened == before, "\(w.collection)")
            #expect(throws: (any Error).self) { try backup.journalKey.sealer.openFields(sealed, context: SealContext.document(w.collection, w.id)) }
            #expect(w.fields.first { $0.key == "ownerID" }?.value == .string("destination-uid"))
        }
        let entry = try #require(plan.writes.first { $0.collection == "activities" })
        #expect(entry.fields.first { $0.key == "viceID" }?.value == .string(habit.id))
        #expect(plan.writes.map(\.collection) == ["vices", "activities", "kitchenItems"])
        #expect(plan.skipped == [.noTime: 1])
    }

    @Test func taggedValues() throws {
        let fields: StoredFields = [
            ("t", .timestamp(seconds: 1_767_323_045, nanoseconds: 500_000_000)), ("b", .bytes(Data([1, 2, 3]))),
            ("m", .map([("a", .int(1)), ("b", .double(2.5))])), ("l", .array([.null, .bool(true), .string("x")])),
        ]
        let json = JSON.encode(BackupTags.encode(fields))
        #expect(
            String(decoding: json, as: UTF8.self)
                == #"{"t":{"$timestamp":[1767323045,500000000]},"b":{"$bytes":"AQID"},"m":{"$map":{"a":1,"b":2.5}},"l":[null,true,"x"]}"#
        )
        #expect(sameFields(try BackupTags.decode(try #require(try JSON.decode(json).object)), fields))
        #expect(throws: BackupFailure.modified) { try BackupTags.decode(.object(JSONObject(["a": .int(1)]))) }
    }
}
