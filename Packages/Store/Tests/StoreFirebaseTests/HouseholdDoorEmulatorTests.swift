@preconcurrency import FirebaseFirestore
import Foundation
import Testing
import Store
import StoreFirebase

// The household door on the emulators under the repo's firestore.rules, which accept only master's batches: start,
// invite, join, bring in, copy out, leave, a leave from a phone that cannot open the key, and the move to a fresh key.
// The Swift-only shelves (mealExtras, eveningSpans) have no rules here, so only the frozen app's five are proved.

private struct Member {
    let uid: String
    let db: Firestore
    let key: JournalKey
    let door: any HouseholdDoor
}

private func member(_ label: String) async throws -> Member {
    let app = try Emulators.app(label)
    let uid = try await Emulators.signUp(app)
    let key = JournalKey.generate()
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("door-\(label)-\(UUID().uuidString)")
    let store = try FirestoreStore(handles: app, uid: uid, sealer: key.sealer, outboxDirectory: dir)
    return Member(uid: uid, db: app.firestore, key: key, door: store.householdDoor(journalKey: key))
}

private func ownKitchenItem(_ m: Member, id: String, name: String) async throws {
    let body = #"{"v":1,"name":"\#(name)","place":"cupboard","amount":500.0,"unit":"g","at":1797000000000,"via":"person"}"#
    try await m.db.collection("kitchenItems").document(id).setData([
        "sealed": m.key.sealer.sealFile(Data(body.utf8), context: SealContext.document("kitchenItems", id)),
        "ownerID": m.uid, "createdAt": Timestamp(date: Date(timeIntervalSince1970: 1_797_000_000)),
    ])
}

private func ids(_ db: Firestore, _ path: String) async throws -> Set<String> {
    Set(try await db.collection(path).getDocuments(source: .server).documents.map(\.documentID))
}

@Suite(.enabled(if: Emulators.enabled), .serialized)
struct HouseholdDoorEmulatorTests {
    init() async throws { try await Emulators.warmUp() }

    @Test func startJoinBringInCopyOutLeaveAndMove() async throws {
        let a = try await member("door-a")
        let b = try await member("door-b")

        let started = try await a.door.create()
        await #expect(throws: HouseholdRefusal.alreadyInHousehold) { _ = try await a.door.create() }
        let shown = try await a.door.invite(to: started, sent: false)
        #expect(shown.invite.inviteID.count == 24)

        try await ownKitchenItem(b, id: "oats-b", name: "Oats")
        try await ownKitchenItem(b, id: "rice-b", name: "Rice")
        let hh = "households/\(started.hid)"
        try await a.db.document("\(hh)/kitchenItems/oats-a").setData([
            "sealed": started.key.sealer.sealFile(
                Data(#"{"v":1,"name":"oat","place":"cupboard","amount":1.0,"unit":"g","at":1,"via":"coach"}"#.utf8),
                context: SealContext.householdDocument(hid: started.hid, shelf: "kitchenItems", id: "oats-a")),
            "rev": 1, "createdAt": Timestamp(date: Date()), "updatedAt": FieldValue.serverTimestamp(),
        ])

        let joined = try await b.door.join(with: shown.invite)
        #expect(joined.key == started.key)
        #expect(Set(joined.record.members) == [a.uid, b.uid])
        await #expect(throws: HouseholdRefusal.inviteGone) { _ = try await b.door.join(with: shown.invite) }

        // B's oats are the household's oat already; only the rice comes in, once.
        try await b.door.bringIn(to: joined)
        try await b.door.bringIn(to: joined)
        let rice = HouseholdIDs.broughtIn(uid: b.uid, shelf: "kitchenItems", sourceID: "rice-b")
        #expect(try await ids(a.db, "\(hh)/kitchenItems") == ["oats-a", rice])

        // B keeps a copy and leaves; the ledger forgets B.
        let written = try await b.door.copyOut(of: joined)
        #expect(written >= 2)
        try await b.door.leave(hid: started.hid, opened: joined)
        let after = try await a.db.document(hh).getDocument(source: .server).data()
        #expect(after?["members"] as? [String] == [a.uid])
        let own = Set(
            try await b.db.collection("kitchenItems").whereField("ownerID", isEqualTo: b.uid).getDocuments(source: .server)
                .documents.map(\.documentID))
        #expect(own.contains("rice-b") && own.contains(HouseholdIDs.copied(shelf: "kitchenItems", id: "oats-a")))

        // A is alone after a join: the move to a fresh key is owed, and leaves the old household behind.
        let left = HouseholdOpened(
            record: HouseholdRecord(hid: started.hid, members: [a.uid], createdBy: a.uid, keyID: started.key.keyID, createdAtMs: nil),
            key: started.key)
        let owed = try #require(await a.door.owedMove(in: left))
        let moved = try await a.door.moveToFreshKey(from: owed)
        #expect(moved.hid == HouseholdIDs.moved(journalKey: a.key, oldHid: started.hid))
        #expect(moved.key != started.key)
        #expect(try await ids(a.db, "households/\(moved.hid)/kitchenItems") == ["oats-a", rice])
        let left2 = try await a.db.collection("households").whereField("members", arrayContains: a.uid).getDocuments(source: .server)
        #expect(left2.documents.map(\.documentID) == [moved.hid], "the old household is gone")
        #expect(await a.door.owedMove(in: moved) == nil)
    }

    @Test func aMemberWhosePhoneCannotOpenTheKeyStillLeaves() async throws {
        let a = try await member("locked-a")
        let c = try await member("locked-c")
        let started = try await a.door.create()
        let shown = try await a.door.invite(to: started, sent: true)
        _ = try await c.door.join(with: shown.invite)
        try await c.door.leave(hid: started.hid, opened: nil)
        let after = try await a.db.document("households/\(started.hid)").getDocument(source: .server).data()
        #expect(after?["members"] as? [String] == [a.uid])
        let mine = try await c.db.collection("households").whereField("members", arrayContains: c.uid).getDocuments(source: .server)
        #expect(mine.documents.isEmpty)
    }
}
