import Foundation
import Testing

@testable import Store

/// A person's hand-added shopping lines and a plan's extras travel in a backup's `more` and land in the new account:
/// the list under the new uid, the extras under the id their plan is restored to, both sealed again with its key.
@Suite struct ShelfRestoreTests {
    @Test func theShoppingListAndAPlansExtrasFollowTheirAccountAndPlan() throws {
        let c = try #require(try Fixtures.cases("09-backup-files.json").first { $0.name == "format-2" })
        let recovery = try RecoveryKey(c.bytes("recoveryKeyB64"))
        let vector = try BackupFile.open(try c.bytes("fileB64"), recoveryKey: recovery)
        let key = vector.journalKey.sealer
        let at = StoredValue.timestamp(seconds: 1_767_323_045, nanoseconds: 0)
        func fileDoc(_ c: String, _ id: String, _ content: String) -> StoredDocument {
            StoredDocument(id: id, data: [
                ("ownerID", .string("source-uid")), ("createdAt", at),
                ("sealed", .bytes(key.sealFile(Data(content.utf8), context: SealContext.document(c, id)))),
            ])
        }
        let plan = #"{"v":1,"weekStart":"2026-12-14"}"#
        let collections = vector.collections + [(name: "mealPlans", documents: [fileDoc("mealPlans", "plan-1", plan)])]
        let more: BackupCollections = [
            (name: "shoppingLists", documents: [fileDoc("shoppingLists", "source-uid", #"{"v":1,"lines":[]}"#)]),
            (name: "mealExtras", documents: [fileDoc("mealExtras", "plan-1", #"{"v":1,"meals":{}}"#)]),
        ]
        let file = BackupFile.write(
            uid: vector.header.uid, journalKey: vector.journalKey, wrapped: vector.header.wrapped, collections: collections,
            households: vector.households, more: more, createdAtMs: vector.header.createdAtMs)
        let backup = try BackupFile.open(file, recoveryKey: recovery)
        #expect(BackupRestore.unsupported(backup).isEmpty)

        let destination = try JournalKey(Data(repeating: 9, count: 32)).sealer
        let restored = BackupRestore.plan(backup, destinationUid: "destination-uid", destination: destination)
        let planID = RestoreID.of(collection: "mealPlans", docID: "plan-1", sourceUid: "source-uid", destinationUid: "destination-uid")
        #expect(restored.ids("mealPlans").contains(planID))
        #expect(restored.ids("shoppingLists") == ["destination-uid"])
        #expect(restored.ids("mealExtras") == [planID])
        for w in restored.writes where w.collection == "shoppingLists" || w.collection == "mealExtras" {
            #expect(w.fields.map(\.key) == ["createdAt", "ownerID", "sealed"])
            let sealed = try #require(w.fields.first { $0.key == "sealed" }?.value.bytes)
            #expect(throws: Never.self) { try destination.openFile(sealed, context: SealContext.document(w.collection, w.id)) }
        }
    }
}
