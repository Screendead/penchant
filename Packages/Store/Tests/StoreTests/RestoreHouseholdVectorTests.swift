import Foundation
import Testing

@testable import Store

/// The rest of the old app's restore (`lib/backup/restore.dart` on master, 339-480 and `checkAgainst`), proved on the
/// old app's format 2 file (09) under a new account: a household's shelves land in the account's own collections at
/// the ids 08 pins, its batches join the coach state's foods, a legacy plaintext habit gets the guessed category,
/// trimmed documents are counted, and a second run of one plan writes only what the first did not.
@Suite struct RestoreHouseholdVectors {
    private let destinationUid = "destination-uid"
    private let destination = try! JournalKey(Data(repeating: 9, count: 32)).sealer
    private let at = StoredValue.timestamp(seconds: 1_767_323_045, nanoseconds: 0)

    private func pinned(_ name: String) throws -> String {
        let c = try #require(try Fixtures.cases("08-restore-ids.json").first { $0.name == name }, "\(name)")
        #expect(try c.text("sourceUid") == "source-uid")
        #expect(try c.text("destinationUid") == destinationUid)
        return try c.text("id")
    }

    private func vectorCase() throws -> JSONObject {
        try #require(try Fixtures.cases("09-backup-files.json").first { $0.name == "format-2" })
    }

    private func vector() throws -> OpenedBackup {
        let c = try vectorCase()
        return try BackupFile.open(try c.bytes("fileB64"), recoveryKey: try RecoveryKey(c.bytes("recoveryKeyB64")))
    }

    /// The vector's household key, recorded beside the file; the restore itself opens it from the member's wrap.
    private func householdKey() throws -> HouseholdKey {
        let h = try #require(try vectorCase()["households"]?.array?.first?.object)
        let key = try HouseholdKey(h.bytes("householdKeyB64"))
        let vector = try vector()
        let wrap = try #require(vector.households.first)
        #expect(
            try HouseholdKey.unwrap(wrap.wrapped, journalKey: vector.journalKey, hid: wrap.hid, uid: vector.header.uid) == key)
        return key
    }

    private func shelfDoc(_ shelf: String, _ id: String, _ content: String, key: HouseholdKey) -> StoredDocument {
        StoredDocument(id: id, data: [
            ("createdAt", at),
            ("sealed", .bytes(key.sealer.sealFile(Data(content.utf8), context: SealContext.householdDocument(hid: "household-1", shelf: shelf, id: id)))),
        ])
    }

    private func ownDoc(_ c: String, _ id: String, _ content: String, key: JournalKey) -> StoredDocument {
        StoredDocument(id: id, data: [
            ("ownerID", .string("source-uid")), ("createdAt", at),
            ("sealed", .bytes(key.sealer.sealFile(Data(content.utf8), context: SealContext.document(c, id)))),
        ])
    }

    /// The vector rewritten with more documents and reopened, as a file the old app could have written.
    private func backup(adding collections: BackupCollections = [], shelves: BackupCollections = [], wrapped: Data? = nil)
        throws -> OpenedBackup
    {
        let vector = try vector()
        var household = try #require(vector.households.first)
        for shelf in shelves {
            if let i = household.shelves.firstIndex(where: { $0.name == shelf.name }) {
                household.shelves[i].documents += shelf.documents
            } else {
                household.shelves.append(shelf)
            }
        }
        if let wrapped { household.wrapped = wrapped }
        let file = BackupFile.write(
            uid: vector.header.uid, journalKey: vector.journalKey, wrapped: vector.header.wrapped,
            collections: vector.collections + collections, households: [household], createdAtMs: vector.header.createdAtMs)
        return try BackupFile.open(file, recoveryKey: try RecoveryKey(try vectorCase().bytes("recoveryKeyB64")))
    }

    private func write(_ plan: RestorePlan, _ c: String, _ id: String) throws -> RestoreWrite {
        try #require(plan.writes.first { $0.collection == c && $0.id == id }, "\(c)/\(id)")
    }

    private func file(_ w: RestoreWrite) throws -> String {
        let sealed = try #require(w.fields.first { $0.key == "sealed" }?.value.bytes)
        return String(decoding: try destination.openFile(sealed, context: SealContext.document(w.collection, w.id)), as: UTF8.self)
    }

    @Test func householdShelvesLandInTheAccountsOwn() throws {
        let key = try householdKey()
        let b = try backup(shelves: [
            (name: "mealPlans", documents: [shelfDoc("mealPlans", "doc-1", #"{"week":"2026-01-05"}"#, key: key)]),
            (name: "dependents", documents: [shelfDoc("dependents", "doc-1", #"{"name":"Kid"}"#, key: key)]),
            (name: "settings", documents: [shelfDoc("settings", "food", #"{"level":2}"#, key: key)]),
        ])
        #expect(BackupRestore.unsupported(b).isEmpty)
        let plan = BackupRestore.plan(b, destinationUid: destinationUid, destination: destination)
        #expect(plan.writes.map(\.collection) == ["vices", "activities", "kitchenItems", "mealPlans", "dependents"])
        #expect(plan.skipped == [.noTime: 1])

        // The vector's own shelf document, opened with the household key at its household path.
        let vectorItem = try #require(b.households.first?.shelves.first { $0.name == "kitchenItems" }?.documents.first)
        let item = try write(plan, "kitchenItems", RestoreID.of(
            collection: "households/kitchenItems", docID: "item-1", sourceUid: "source-uid", destinationUid: destinationUid))
        let before = try key.sealer.openFile(
            try #require(vectorItem["sealed"]?.bytes),
            context: SealContext.householdDocument(hid: "household-1", shelf: "kitchenItems", id: "item-1"))
        #expect(try file(item) == String(decoding: before, as: UTF8.self))
        #expect(item.fields.map(\.key) == ["createdAt", "ownerID", "sealed"])
        #expect(item.fields.first { $0.key == "createdAt" }?.value == vectorItem["createdAt"])
        #expect(item.fields.first { $0.key == "ownerID" }?.value == .string(destinationUid))

        #expect(try file(try write(plan, "mealPlans", try pinned("households/mealPlans"))) == #"{"week":"2026-01-05"}"#)
        #expect(try file(try write(plan, "dependents", try pinned("households/dependents"))) == #"{"name":"Kid"}"#)
        // Neither key the backup carries opens what is written.
        for w in plan.writes where w.collection != "vices" && w.collection != "activities" {
            let sealed = try #require(w.fields.first { $0.key == "sealed" }?.value.bytes)
            #expect(throws: (any Error).self) { try key.sealer.openFile(sealed, context: SealContext.document(w.collection, w.id)) }
            #expect(throws: (any Error).self) { try b.journalKey.sealer.openFile(sealed, context: SealContext.document(w.collection, w.id)) }
        }
    }

    @Test func aBroughtInItemLandsOverItsOwnAndALeftItemGoes() throws {
        let key = try householdKey()
        let journal = try vector().journalKey
        let broughtID = HouseholdIDs.broughtIn(uid: "source-uid", shelf: "kitchenItems", sourceID: "doc-1")
        let b = try backup(
            adding: [(name: "kitchenItems", documents: [
                ownDoc("kitchenItems", "doc-1", #"{"name":"Rice","qty":1}"#, key: journal),
                ownDoc("kitchenItems", "own-2", #"{"name":"Oats"}"#, key: journal),
            ])],
            shelves: [
                (name: "kitchenItems", documents: [shelfDoc("kitchenItems", broughtID, #"{"name":"Rice","qty":3}"#, key: key)]),
                (name: "settings", documents: [shelfDoc("settings", "broughtIn", #"{"v":1,"members":["source-uid"]}"#, key: key)]),
            ])
        let plan = BackupRestore.plan(b, destinationUid: destinationUid, destination: destination)
        let items = plan.writes.filter { $0.collection == "kitchenItems" }
        let householdItem = RestoreID.of(
            collection: "households/kitchenItems", docID: "item-1", sourceUid: "source-uid", destinationUid: destinationUid)
        let expected = [try pinned("kitchenItems"), householdItem].sorted()
        #expect(items.map(\.id).sorted() == expected)
        #expect(try file(try write(plan, "kitchenItems", try pinned("kitchenItems"))) == #"{"name":"Rice","qty":3}"#)

        // Not listed as brought in: the own item the household no longer holds stays.
        let notIn = try backup(
            adding: [(name: "kitchenItems", documents: [ownDoc("kitchenItems", "own-2", #"{"name":"Oats"}"#, key: journal)])],
            shelves: [(name: "settings", documents: [shelfDoc("settings", "broughtIn", #"{"v":1,"members":["someone-else"]}"#, key: key)])])
        let kept = BackupRestore.plan(notIn, destinationUid: destinationUid, destination: destination)
        #expect(kept.writes.filter { $0.collection == "kitchenItems" }.count == 2)
    }

    @Test func batchesJoinTheCoachStatesFoodsFirst() throws {
        let key = try householdKey()
        let journal = try vector().journalKey
        let state = ownDoc(
            "coachState", "source-uid",
            #"{"rev":4,"foods":[{"name":"Chili","kcal":500},{"name":"Toast","counts":{"habits":[{"habit":"doc-1"}]}}]}"#, key: journal)
        let b = try backup(
            adding: [(name: "coachState", documents: [state])],
            shelves: [(name: "batches", documents: [
                shelfDoc("batches", "batch-1", #"{"name":" chili ","counts":{"habits":[{"habit":"doc-1"}]}}"#, key: key),
                shelfDoc("batches", "batch-2", "not json", key: key),
            ])])
        let plan = BackupRestore.plan(b, destinationUid: destinationUid, destination: destination)
        #expect(!plan.writes.contains { $0.collection == "households/batches" || $0.id.contains("batch") })
        let vice = try pinned("vices")
        #expect(
            try file(try write(plan, "coachState", destinationUid))
                == #"{"rev":1,"foods":[{"name":" chili ","counts":{"habits":[{"habit":"\#(vice)"}]}},{"name":"Toast","counts":{"habits":[{"habit":"\#(vice)"}]}}]}"#)
        #expect(plan.skipped == [.noTime: 1])

        // With no coach state in the file, the batches have nowhere to go and nothing else changes.
        let without = try backup(shelves: [(name: "batches", documents: [shelfDoc("batches", "batch-1", #"{"name":"Chili"}"#, key: key)])])
        let alone = BackupRestore.plan(without, destinationUid: destinationUid, destination: destination)
        #expect(alone.writes.map(\.collection) == ["vices", "activities", "kitchenItems"])
        #expect(alone.skipped == [.noTime: 1])
    }

    @Test func aWrapThatWillNotOpenSkipsTheShelves() throws {
        let b = try backup(wrapped: Data(repeating: 1, count: HouseholdKey.wrappedLength))
        let plan = BackupRestore.plan(b, destinationUid: destinationUid, destination: destination)
        #expect(plan.writes.map(\.collection) == ["vices", "activities"])
        #expect(plan.skipped == [.noTime: 1, .earlierKey: 1])
    }

    @Test func aLegacyHabitGetsTheGuessedCategory() throws {
        func legacy(_ id: String, _ extra: StoredFields) -> StoredDocument {
            StoredDocument(id: id, data: [("ownerID", .string("source-uid")), ("createdAt", at), ("archived", .bool(false))] + extra)
        }
        let b = try backup(adding: [])
        var collections = b.collections
        let i = try #require(collections.firstIndex { $0.name == "vices" })
        collections[i].documents += [
            legacy("wine", [("name", .string("Red wine")), ("unit", .string("drink"))]),
            legacy("steak", [("name", .string("Steak"))]),
            legacy("tea", [("name", .string("Green Tea"))]),
            legacy("kept", [("name", .string("Beer")), ("category", .string("food"))]),
            legacy("odd", [("name", .string("Coffee")), ("colour", .string("red"))]),
            legacy("dated", [("name", .string("Wine")), ("writtenAt", at), ("abv", .timestamp(seconds: 1, nanoseconds: 0))]),
        ]
        var opened = b
        opened.collections = collections
        let plan = BackupRestore.plan(opened, destinationUid: destinationUid, destination: destination)
        func content(_ id: String) throws -> JSONObject {
            let w = try write(plan, "vices", RestoreID.of(collection: "vices", docID: id, sourceUid: "source-uid", destinationUid: destinationUid))
            return try destination.openFields(
                try #require(w.fields.first { $0.key == "sealed" }?.value.bytes), context: SealContext.document("vices", w.id))
        }
        #expect(try content("wine") == JSONObject(["name": .string("Red wine"), "unit": .string("drink"), "category": .string("alcohol")]))
        #expect(try content("steak")["category"] == .string("other"))
        #expect(try content("tea")["category"] == .string("caffeine"))
        #expect(try content("kept")["category"] == .string("food"))
        // A field no rule knows is left out and counted; a value JSON cannot hold skips the habit, as the old app's
        // jsonEncode does.
        #expect(try content("odd") == JSONObject(["name": .string("Coffee"), "category": .string("caffeine")]))
        #expect(plan.trimmed == 1)
        #expect(plan.skipped == [.noTime: 1, .tooLong: 1])
    }

    @Test func guessesFollowTheOldAppsKeywords() {
        let cases: [(String, HabitCategory)] = [
            ("Wine", .alcohol), ("Cocktails", .alcohol), ("Espresso", .caffeine), ("Energy drinks", .caffeine),
            ("Smoking", .nicotine), ("Vape", .nicotine), ("Weed", .cannabis), ("Sweets", .food), ("Junk food", .food),
            ("Gambling", .gambling), ("Steak", .other), ("Instead", .other), ("ice-tea", .caffeine), ("_tea", .other),
            ("éwine", .alcohol), ("", .other),
        ]
        for (name, category) in cases { #expect(BackupRestore.guessCategory(name) == category, "\(name)") }
    }

    /// A run cut short leaves some of the plan's documents written; the next run of the same file plans the same ids
    /// and writes only the rest. Anything else in the account refuses the run before it writes.
    @Test func aSecondRunWritesOnlyWhatTheFirstDidNot() throws {
        let b = try backup()
        let plan = BackupRestore.plan(b, destinationUid: destinationUid, destination: destination)
        let again = BackupRestore.plan(b, destinationUid: destinationUid, destination: destination)
        #expect(plan.writes.map(\.id) == again.writes.map(\.id))

        let empty = try plan.checked(against: [:])
        #expect(empty.plan.writes == plan.writes)
        #expect(empty.alreadyThere == 0)

        let first = try #require(plan.writes.first)
        let resumed = try again.checked(against: [first.collection: [first.id], "moods": []])
        #expect(resumed.alreadyThere == 1)
        #expect(resumed.plan.writes == Array(again.writes.dropFirst()))
        #expect(resumed.plan.skipped == plan.skipped)

        #expect(throws: RestoreNotEmpty(counts: ["vices": 1, "coachPhotos": 1])) {
            try again.checked(against: ["vices": [first.id, "someone-elses"], "coachPhotos": ["photo"]])
        }
    }
}
