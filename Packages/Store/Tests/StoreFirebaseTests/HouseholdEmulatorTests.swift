@preconcurrency import FirebaseFirestore
import Foundation
import Testing
import Actions
import ActionsFirebase
import Store
import StoreFirebase

// A mixed household on the emulators under master's firestore.rules: one member on the frozen app, the other on this
// one. The frozen member's shelves are seeded with the Dart-made envelopes of known-answer set 13 (kitchen item,
// child, plan and its ticks, brought-in settings), under that set's household key and ids. `settings/food` and the
// summaries have no Dart vector; they are sealed here in the shape read from lib/household/. The Swift member logs a
// meal, changes their goal and rewrites their summary; afterwards every document but their own summary is as it was,
// and that one changed only in `sealed` and `updatedAt`.

private let london = TimeZone(identifier: "Europe/London")!

private struct Shelf {
    let path: String
    let sealed: Data
    let createdAt: Timestamp
    let ticks: Data?
}

private func fixtureShelves() throws -> (key: HouseholdKey, shelves: [Shelf]) {
    let url = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("fixtures/known-answers/13-more-stored-documents.json")
    let cases = try #require(try JSON.decode(Data(contentsOf: url)).object?["cases"]?.array).compactMap(\.object)
    var key: HouseholdKey?
    var shelves: [Shelf] = []
    for c in cases {
        guard let name = c["name"]?.string, name.hasPrefix("households/household-1/"), !name.hasSuffix("-ticks"),
            !name.contains("summaries"), let path = c["path"]?.string, let stored = c["stored"]?.object
        else { continue }
        let keyText = try #require(c["keyB64"]?.string)
        key = try HouseholdKey(try #require(Data(base64Encoded: keyText)))
        func bytes(_ field: String) -> Data? { stored[field]?.object?["$bytes"]?.string.flatMap { Data(base64Encoded: $0) } }
        let at = try #require(stored["createdAt"]?.object?["$timestamp"]?.array)
        shelves.append(
            Shelf(
                path: path, sealed: try #require(bytes("sealed")),
                createdAt: Timestamp(seconds: at[0].int ?? 0, nanoseconds: Int32(at[1].int ?? 0)),
                ticks: bytes("ticks")))
    }
    return (try #require(key), shelves)
}

/// Every document under the household the frozen member can read, raw, by path.
private func snapshot(_ db: Firestore, hid: String, uid: String) async throws -> [String: StoredDocument] {
    var out: [String: StoredDocument] = [:]
    let home = db.collection("households").document(hid)
    let record = try await home.getDocument(source: .server)
    out[record.reference.path] = StoredDocument(id: record.documentID, data: fields(record.data() ?? [:]))
    let wrap = try await home.collection("keys").document(uid).getDocument(source: .server)
    out[wrap.reference.path] = StoredDocument(id: wrap.documentID, data: fields(wrap.data() ?? [:]))
    for shelf in HouseholdShelfName.allCases.map(\.rawValue) + ["summaries"] {
        for d in try await home.collection(shelf).getDocuments(source: .server).documents {
            out[d.reference.path] = StoredDocument(id: d.documentID, data: fields(d.data()))
        }
    }
    return out
}

private func fields(_ data: [String: Any]) -> StoredFields {
    data.keys.sorted().map { k in
        let v = data[k]!
        if let t = v as? Timestamp { return (k, .timestamp(seconds: t.seconds, nanoseconds: Int64(t.nanoseconds))) }
        if let d = v as? Data { return (k, .bytes(d)) }
        if let n = v as? NSNumber { return (k, .int(n.int64Value)) }
        if let s = v as? String { return (k, .string(s)) }
        if let a = v as? [String] { return (k, .array(a.map(StoredValue.string))) }
        return (k, .null)
    }
}

private func firstView(_ stream: AsyncStream<HouseholdView>, where ok: @escaping @Sendable (HouseholdView) -> Bool) async -> HouseholdView? {
    await withTaskGroup(of: HouseholdView?.self) { group in
        group.addTask {
            for await v in stream where ok(v) { return v }
            return nil
        }
        group.addTask {
            try? await Task.sleep(for: .seconds(20))
            return nil
        }
        let first = await group.next() ?? nil
        group.cancelAll()
        return first
    }
}

@Suite(.enabled(if: Emulators.enabled), .serialized)
struct HouseholdEmulatorTests {
    init() async throws { try await Emulators.warmUp() }

    @Test func theFrozenMembersShelvesAreUntouchedByTheSwiftMember() async throws {
        let (key, shelves) = try fixtureShelves()
        let hid = "household-1"

        // The frozen member starts the household and fills it, as the Flutter app writes each document.
        let frozenApp = try Emulators.app("frozen")
        let frozen = try await Emulators.signUp(frozenApp)
        let frozenKey = JournalKey.generate()
        let db = frozenApp.firestore
        let home = db.collection("households").document(hid)
        try await home.setData([
            "members": [frozen], "createdBy": frozen, "createdAt": FieldValue.serverTimestamp(), "keyID": key.keyID,
        ])
        try await home.collection("keys").document(frozen).setData([
            "wrapped": key.wrap(for: frozenKey, hid: hid, uid: frozen), "createdAt": FieldValue.serverTimestamp(),
        ])
        for s in shelves {
            let doc = db.document(s.path)
            try await doc.setData([
                "sealed": s.sealed, "rev": 1, "createdAt": s.createdAt, "updatedAt": FieldValue.serverTimestamp(),
            ])
            if let ticks = s.ticks { try await doc.updateData(["ticks": ticks]) }
        }
        let opened = HouseholdOpened(
            record: HouseholdRecord(hid: hid, members: [frozen], createdBy: frozen, keyID: key.keyID, createdAtMs: nil),
            key: key)
        let food = #"{"v":1,"buying":"few","budget":{"amount":60.0,"currency":"GBP"},"seeded":["\#(frozen)"],"edited":[]}"#
        try await home.collection("settings").document("food").setData([
            "sealed": key.sealer.sealFile(Data(food.utf8), context: SealContext.householdDocument(hid: hid, shelf: "settings", id: "food")),
            "rev": 1, "createdAt": FieldValue.serverTimestamp(), "updatedAt": FieldValue.serverTimestamp(),
        ])
        // The shelves this build never opens, sealed in the shape read from the Dart: a cooked batch (portions both
        // can log; a stand-in body, as nothing here reads it) and the ticks already applied to the kitchen.
        for (shelf, id, body) in [
            ("batches", "batch-1", #"{"name":"Chilli","batch":{"items":[{"name":"beans","amount":400,"unit":"g"}],"servings":4}}"#),
            ("settings", "ticksApplied", #"{"v":1,"ids":["tick-1"]}"#),
        ] {
            try await home.collection(shelf).document(id).setData([
                "sealed": key.sealer.sealFile(Data(body.utf8), context: SealContext.householdDocument(hid: hid, shelf: shelf, id: id)),
                "rev": 1, "createdAt": FieldValue.serverTimestamp(), "updatedAt": FieldValue.serverTimestamp(),
            ])
        }
        let partner = try #require(HouseholdSummary.read(try JSON.decode(Data(
            #"{"v":1,"name":"Sam","targets":{"proteinLowG":70,"proteinAimLowG":80,"proteinAimHighG":110,"fatLowG":30,"fatHighG":90},"words":1,"at":"2026-12-19"}"#.utf8))))
        try await home.collection("summaries").document(frozen).setData([
            "sealed": opened.sealSummary(partner, uid: frozen), "createdAt": FieldValue.serverTimestamp(),
            "updatedAt": FieldValue.serverTimestamp(),
        ])
        let invite = HouseholdInvite.generate()
        try await db.collection("householdInvites").document(invite.inviteID).setData([
            "hid": hid, "sealedKey": invite.seal(key, hid: hid), "createdBy": frozen,
            "createdAt": FieldValue.serverTimestamp(), "expiresAt": Timestamp(date: Date().addingTimeInterval(900)),
        ])

        // The Swift member joins as the frozen app's join batch does; their summary is already there from the
        // frozen app, with a key a later build added.
        try await Emulators.warmUp()
        let swiftApp = try Emulators.app("swift", persistent: true)
        let me = try await Emulators.signUp(swiftApp)
        let myKey = JournalKey.generate()
        let mine = swiftApp.firestore.collection("households").document(hid)
        let join = swiftApp.firestore.batch()
        join.updateData(["members": FieldValue.arrayUnion([me]), "joinedWith": invite.inviteID], forDocument: mine)
        join.setData(
            ["wrapped": key.wrap(for: myKey, hid: hid, uid: me), "createdAt": FieldValue.serverTimestamp()],
            forDocument: mine.collection("keys").document(me))
        join.deleteDocument(swiftApp.firestore.collection("householdInvites").document(invite.inviteID))
        try await join.commit()
        let before = try #require(HouseholdSummary.read(try JSON.decode(Data(
            #"{"v":1,"name":"Jack","targets":{"proteinLowG":90,"proteinAimLowG":105,"proteinAimHighG":130,"fatLowG":40,"fatHighG":120},"words":1,"at":"2026-12-18","level":1}"#.utf8))))
        try await mine.collection("summaries").document(me).setData([
            "sealed": opened.sealSummary(before, uid: me), "createdAt": FieldValue.serverTimestamp(),
            "updatedAt": FieldValue.serverTimestamp(),
        ])

        let seeded = try await snapshot(db, hid: hid, uid: frozen)

        // The Swift side opens the household and reads every shelf it needs.
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("household-outbox-\(UUID().uuidString)")
        let store = try FirestoreStore(handles: swiftApp, uid: me, sealer: myKey.sealer, outboxDirectory: dir)
        let view = try #require(await firstView(store.household(journalKey: myKey, sinceWeek: "2026-11-02")) {
            $0.fromServer && $0.opened != nil
        })
        #expect(view.opened?.key == key)
        #expect(view.food?.buying == .few)
        #expect(view.food?.budget?.amount == 60 && view.food?.budget?.currency == "GBP")
        #expect(view.summaries[frozen] == partner)
        #expect(view.summaries[me]?.rest == JSONObject(["level": .int(1)]))
        #expect(view.ownSummaryExists)
        #expect(view.plans.map(\.weekStart) == ["2026-11-02"])

        // Every seeded shelf opens under the household key; the Dart-made plan, item and child read.
        for (path, doc) in seeded where !path.contains("/keys/") && !path.contains("/summaries/") && path != "households/\(hid)" {
            let parts = path.split(separator: "/").map(String.init)
            let shelf = try #require(HouseholdShelfName(rawValue: parts[2]))
            let body = opened.open(try #require(doc["sealed"]?.bytes), shelf: shelf, id: parts[3])
            #expect(body != nil, "\(path) will not open")
            if shelf == .mealPlans { #expect(body.flatMap(MealPlan.read) != nil) }
            if shelf == .kitchenItems { #expect(body?.object.flatMap(KitchenItem.read) != nil) }
            if shelf == .dependents { #expect(body.flatMap(Dependent.read) != nil) }
        }

        // It logs a meal and changes its goal: both land in its own documents.
        let runner = ActionRunner(journal: FirestoreJournal(store), sealer: myKey.sealer)
        let ctx = ActionContext(person: me, timeZone: london, now: Date(), via: .sheet)
        let today = DayKey(year: 2026, month: 12, day: 19)!.text
        #expect(try await runner.run(MealLog.self, .init(day: today, text: "Porridge"), ctx: ctx, confirmed: true).outcome == .applied)
        #expect(try await runner.run(
            IntakeAnswerSave.self, .init(id: "goals.look", choices: ["Lose fat"]), ctx: ctx, confirmed: true).outcome == .applied)

        // Its summary is rewritten as the frozen app writes it, the later key kept. The new figures themselves come
        // from HouseholdSummary.toSend (EngineTests), which this package cannot import.
        var next = before
        next.at = "2026-12-20"
        next.targets?.targets.proteinAimLowG = 95
        try await store.putHouseholdSummary(next, in: try #require(view.opened), exists: true)

        let after = try await snapshot(db, hid: hid, uid: frozen)
        #expect(Set(after.keys) == Set(seeded.keys))
        let mySummary = "households/\(hid)/summaries/\(me)"
        for (path, doc) in seeded where path != mySummary {
            #expect(after[path] == doc, "\(path) changed")
        }
        let was = try #require(seeded[mySummary])
        let now = try #require(after[mySummary])
        #expect(now["createdAt"] == was["createdAt"])
        #expect(Set(now.data.map(\.key)) == ["sealed", "createdAt", "updatedAt"])
        let sealedNow = try #require(now["sealed"]?.bytes)
        let reread = try #require(opened.openSummary(sealedNow, uid: me))
        #expect(reread.targets?.targets.proteinAimLowG == 95)
        #expect(reread.rest == JSONObject(["level": .int(1)]))
        #expect(reread.sameAs(next))

        // A backup holds the household as the frozen app's does: every shelf as stored, the member's own summary only.
        let backups = try await store.householdBackups(journalKey: myKey)
        #expect(backups.count == 1)
        let backup = try #require(backups.first)
        #expect(backup.hid == hid && backup.keyID == key.keyID)
        #expect(try HouseholdKey.unwrap(backup.wrapped, journalKey: myKey, hid: hid, uid: me) == key)
        #expect(backup.summary == sealedNow)
        #expect(backup.shelves.map(\.name) == HouseholdShelfName.allCases.map(\.rawValue))
        for (name, documents) in backup.shelves {
            let stored = after.filter { $0.key.hasPrefix("households/\(hid)/\(name)/") }
            #expect(Set(documents.map { "households/\(hid)/\(name)/\($0.id)" }) == Set(stored.keys), "\(name)")
            for d in documents {
                let was = try #require(stored["households/\(hid)/\(name)/\(d.id)"])
                #expect(d.data.map(\.key) == ["rev", "sealed", "createdAt"])
                for (k, v) in d.data { #expect(was[k] == v, "\(name)/\(d.id).\(k)") }
            }
        }
    }
}
