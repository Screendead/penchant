import Foundation
import Testing

@testable import Store

/// Moods, meals, the coach state and day marks restored from the old app's format 2 file (09) under a new account:
/// every id their content names of another document is renamed to the id 08 pins for that document, and the
/// backup's key opens none of what is written.
@Suite struct RestoreRenameVectors {
    private let destinationUid = "destination-uid"

    private func pinned(_ name: String) throws -> String {
        let c = try #require(try Fixtures.cases("08-restore-ids.json").first { $0.name == name }, "\(name)")
        #expect(try c.text("sourceUid") == "source-uid")
        #expect(try c.text("destinationUid") == "destination-uid")
        return try c.text("id")
    }

    private func json(_ text: String) throws -> JSONObject { try #require(try JSON.decode(Data(text.utf8)).object) }

    private func backup() throws -> OpenedBackup {
        let c = try #require(try Fixtures.cases("09-backup-files.json").first { $0.name == "format-2" })
        let recovery = try RecoveryKey(c.bytes("recoveryKeyB64"))
        let vector = try BackupFile.open(try c.bytes("fileB64"), recoveryKey: recovery)
        #expect(vector.header.uid == "source-uid")
        let key = vector.journalKey.sealer
        let at = StoredValue.timestamp(seconds: 1_767_323_045, nanoseconds: 0)
        func fieldDoc(_ c: String, _ id: String, _ content: String, day: String? = nil) throws -> StoredDocument {
            var data: StoredFields = [("ownerID", .string("source-uid")), ("createdAt", at)]
            if let day { data.append(("day", .string(day))) }
            data.append(("sealed", .bytes(try key.sealFields(try json(content), context: SealContext.document(c, id)))))
            return StoredDocument(id: id, data: data)
        }
        func fileDoc(_ c: String, _ id: String, _ content: String) -> StoredDocument {
            StoredDocument(id: id, data: [
                ("ownerID", .string("source-uid")), ("createdAt", at),
                ("sealed", .bytes(key.sealFile(Data(content.utf8), context: SealContext.document(c, id)))),
            ])
        }
        let collections = vector.collections + [
            (name: "moods", documents: [
                try fieldDoc("moods", "doc-1", #"{"activity":"doc-1","about":["habit:doc-1","work"],"word":"calm"}"#)
            ]),
            (name: "coachState", documents: [
                fileDoc("coachState", "source-uid", #"{"rev":7,"verdicts":[{"messageId":"doc-1","x":1}],"album":[{"id":"p"}],"usuals":{"doc-1":2},"unshared":["doc-1"],"undos":[{"changes":{"album":{}}},{"took":["doc-1"],"meal":{"doc":"entry-1","was":{"via":"tap","items":[]}}}],"keep":1.5}"#)
            ]),
            (name: "meals", documents: [
                fileDoc("meals", "entry-1", #"{"via":"tap","items":[{"counts":[{"habit":"doc-1","entry":"doc-1"}]}]}"#),
                fileDoc("meals", "doc-1", #"{"via":"typed","items":[]}"#),
                fileDoc("meals", "not-json", "plain bytes"),
            ]),
        ]
        let more: BackupCollections = [
            (name: "dayStates", documents: [
                try fieldDoc("dayStates", "source-uid_2026-01-02", #"{"v":1,"clean":["doc-1"],"via":"today"}"#, day: "2026-01-02"),
                try fieldDoc("dayStates", "source-uid_2026-01-03", #"{"v":1,"clean":"all","via":"today"}"#, day: "2026-01-03"),
                try fieldDoc("dayStates", "source-uid_bad", #"{"v":1}"#, day: "January"),
            ]),
            (name: "dateMarkers", documents: [
                try fieldDoc("dateMarkers", "marker-1", #"{"v":1,"day":"2026-01-02","name":"New job","habit":"doc-1"}"#),
                try fieldDoc("dateMarkers", "marker-2", #"{"v":1,"day":"2026-01-03","name":"Moved"}"#),
            ]),
            (name: "calls", documents: [
                try fieldDoc(
                    "calls", "source-uid_2026-01-05",
                    #"{"v":1,"week":"2026-01-05","guesses":[{"habit":"doc-1","low":8,"high":10,"madeOn":"2026-01-06"}]}"#)
            ]),
        ]
        let file = BackupFile.write(
            uid: vector.header.uid, journalKey: vector.journalKey, wrapped: vector.header.wrapped,
            collections: collections, households: vector.households, more: more, createdAtMs: vector.header.createdAtMs)
        return try BackupFile.open(file, recoveryKey: recovery)
    }

    @Test func idsInsideSealedContentAreRenamed() throws {
        let backup = try backup()
        #expect(BackupRestore.unsupported(backup).isEmpty)
        let destination = try JournalKey(Data(repeating: 9, count: 32)).sealer
        let plan = BackupRestore.plan(backup, destinationUid: destinationUid, destination: destination)
        #expect(plan.writes.map(\.collection) == ["vices", "activities", "moods", "coachState", "meals", "meals", "meals", "kitchenItems", "dayStates", "dayStates", "dateMarkers", "dateMarkers", "calls"])
        #expect(plan.skipped == [.noTime: 1, .badDay: 1])

        let vice = try pinned("vices"), entry = try pinned("activities")
        func write(_ c: String, _ id: String) throws -> RestoreWrite {
            try #require(plan.writes.first { $0.collection == c && $0.id == id }, "\(c)/\(id)")
        }
        func fields(_ w: RestoreWrite) throws -> JSONObject {
            try destination.openFields(try #require(w.fields.first { $0.key == "sealed" }?.value.bytes), context: SealContext.document(w.collection, w.id))
        }
        func file(_ w: RestoreWrite) throws -> Data {
            try destination.openFile(try #require(w.fields.first { $0.key == "sealed" }?.value.bytes), context: SealContext.document(w.collection, w.id))
        }

        let mood = try write("moods", try pinned("moods"))
        #expect(try fields(mood) == (try json(#"{"activity":"\#(entry)","about":["habit:\#(vice)","work"],"word":"calm"}"#)))

        let state = try write("coachState", destinationUid)
        #expect(state.fields.map(\.key) == ["createdAt", "rev", "ownerID", "sealed"])
        #expect(state.fields.first { $0.key == "rev" }?.value == .int(1))
        let message = try pinned("coachMessages"), tapMeal = try pinned("tap-meal")
        #expect(
            String(decoding: try file(state), as: UTF8.self)
                == #"{"rev":1,"verdicts":[{"messageId":"\#(message)","x":1}],"usuals":{"\#(vice)":2},"unshared":["\#(vice)"],"undos":[{"took":["\#(entry)"],"meal":{"doc":"\#(tapMeal)","was":{"via":"tap","items":[]}}}],"keep":1.5}"#)

        let tap = try write("meals", tapMeal)
        #expect(String(decoding: try file(tap), as: UTF8.self) == #"{"via":"tap","items":[{"counts":[{"habit":"\#(vice)","entry":"\#(entry)"}]}]}"#)
        #expect(String(decoding: try file(try write("meals", try pinned("meals"))), as: UTF8.self) == #"{"via":"typed","items":[]}"#)
        let plain = try #require(plan.writes.last { $0.collection == "meals" })
        #expect(try file(plain) == Data("plain bytes".utf8))

        let marked = try write("dayStates", "destination-uid_2026-01-02")
        #expect(marked.fields.map(\.key) == ["day", "createdAt", "ownerID", "sealed"])
        #expect(try fields(marked) == (try json(#"{"v":1,"clean":["\#(vice)"],"via":"today"}"#)))
        #expect(try fields(try write("dayStates", "destination-uid_2026-01-03")) == (try json(#"{"v":1,"clean":"all","via":"today"}"#)))

        let marker = try write(
            "dateMarkers",
            RestoreID.of(collection: "dateMarkers", docID: "marker-1", sourceUid: "source-uid", destinationUid: destinationUid))
        #expect(marker.fields.map(\.key) == ["createdAt", "ownerID", "sealed"])
        #expect(try fields(marker) == (try json(#"{"v":1,"day":"2026-01-02","name":"New job","habit":"\#(vice)"}"#)))
        let week = try write("calls", "destination-uid_2026-01-05")
        #expect(week.fields.map(\.key) == ["createdAt", "ownerID", "sealed"])
        #expect(
            try fields(week)
                == (try json(#"{"v":1,"week":"2026-01-05","guesses":[{"habit":"\#(vice)","low":8,"high":10,"madeOn":"2026-01-06"}]}"#)))

        // Restore never adopts the backup's key: nothing written opens with it.
        let old = backup.journalKey.sealer
        for w in plan.writes {
            let sealed = try #require(w.fields.first { $0.key == "sealed" }?.value.bytes)
            let context = SealContext.document(w.collection, w.id)
            if BackupRestore.fileSealed.contains(w.collection) {
                #expect(throws: (any Error).self) { try old.openFile(sealed, context: context) }
            } else {
                #expect(throws: (any Error).self) { try old.openFields(sealed, context: context) }
            }
            #expect(w.fields.first { $0.key == "ownerID" }?.value == .string(destinationUid))
        }
    }

    @Test func anotherNewCollectionIsStillRefused() throws {
        var b = try backup()
        b.more.append((name: "somethingNewer", documents: [StoredDocument(id: "x", data: [])]))
        #expect(BackupRestore.unsupported(b) == ["somethingNewer"])
    }
}
