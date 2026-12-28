@preconcurrency import FirebaseFirestore
import Foundation
import Testing
import Actions
import ActionsFirebase
import Store
import StoreFirebase

// The food shelves on the emulators under this branch's firestore.rules: a household seeded as the frozen app writes
// it (shelfCreateFields), changed by the Swift writer, and a person alone writing their own collections.

private func tempDir(_ name: String) -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("\(name)-\(UUID().uuidString)")
}

private func raw(_ ref: DocumentReference) async throws -> [String: Any] {
    try await ref.getDocument(source: .server).data() ?? [:]
}

private func firstView(_ stream: AsyncStream<FoodShelvesView>, where ok: @escaping @Sendable (FoodShelvesView) -> Bool) async
    -> FoodShelvesView?
{
    await withTaskGroup(of: FoodShelvesView?.self) { group in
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

private let item = JSONObject([
    "v": .int(1), "name": .string("Oats"), "place": .string("cupboard"), "amount": .double(500), "unit": .string("g"),
    "at": .int(1_793_655_600_000), "via": .string("person"),
])

/// A household of one Swift member, made as the frozen app makes it, with a kitchen item and a plan already on its
/// shelves the way the frozen app writes them.
private struct Household {
    let db: Firestore
    let hid: String
    let key: HouseholdKey
    let store: FirestoreStore
    let journal: FirestoreJournal
    let journalKey: JournalKey
    let uid: String

    var home: DocumentReference { db.collection("households").document(hid) }

    static func make() async throws -> Household {
        try await Emulators.warmUp()
        let app = try Emulators.app("shelves")
        let uid = try await Emulators.signUp(app)
        let journalKey = JournalKey.generate()
        let key = HouseholdKey.generate()
        let hid = "h-\(UUID().uuidString.prefix(12))"
        let db = app.firestore
        let home = db.collection("households").document(hid)
        try await home.setData(["members": [uid], "createdBy": uid, "createdAt": FieldValue.serverTimestamp(), "keyID": key.keyID])
        try await home.collection("keys").document(uid).setData([
            "wrapped": key.wrap(for: journalKey, hid: hid, uid: uid), "createdAt": FieldValue.serverTimestamp(),
        ])
        var frozenItem = item
        frozenItem["later"] = .string("a key a newer frozen build wrote")
        for (shelf, id, body) in [("kitchenItems", "kitchen-1", frozenItem), ("mealPlans", "2026-11-02", item)] {
            try await home.collection(shelf).document(id).setData([
                "sealed": key.sealer.sealFile(JSON.encode(body), context: SealContext.householdDocument(hid: hid, shelf: shelf, id: id)),
                "rev": 1, "createdAt": Timestamp(date: Date(timeIntervalSince1970: 1_793_655_600)),
                "updatedAt": FieldValue.serverTimestamp(),
            ])
        }
        let store = try FirestoreStore(handles: app, uid: uid, sealer: journalKey.sealer, outboxDirectory: tempDir("shelves-outbox"))
        return Household(db: db, hid: hid, key: key, store: store, journal: FirestoreJournal(store, journalKey: journalKey), journalKey: journalKey,
            uid: uid)
    }
}

@Suite(.enabled(if: Emulators.enabled), .serialized)
struct FoodShelvesEmulatorTests {
    @Test func aFrozenDocumentKeepsAKeyThisBuildDoesNotKnow() async throws {
        let h = try await Household.make()
        let shelves = try await h.journal.foodShelves()
        #expect(shelves.home == .household(hid: h.hid, members: [h.uid]))
        let before = try await raw(h.home.collection("kitchenItems").document("kitchen-1"))
        let doc = try #require(try await shelves.doc(.kitchenItems, id: "kitchen-1"))
        #expect(doc.rev == 1)
        var body = doc.body
        body["amount"] = .double(250)
        try await shelves.apply([.put(.kitchenItems, id: doc.id, body: body, basedOn: doc.rev, createdAtMs: 0)], action: "t")

        let after = try await raw(h.home.collection("kitchenItems").document("kitchen-1"))
        #expect(Set(after.keys) == ["sealed", "rev", "createdAt", "updatedAt"])
        #expect((after["rev"] as? NSNumber)?.int64Value == 2)
        #expect(after["createdAt"] as? Timestamp == before["createdAt"] as? Timestamp)
        let again = try #require(try await shelves.doc(.kitchenItems, id: "kitchen-1"))
        #expect(again.body["later"] == .string("a key a newer frozen build wrote"))
        #expect(again.body["amount"] == .double(250))
        #expect(again.body.keys == doc.body.keys)
    }

    @Test func twoWritersOnOneRevAndTheSecondConflicts() async throws {
        let h = try await Household.make()
        // The shelves do not keep the store open, and nothing below names `h` again.
        defer { withExtendedLifetime(h) {} }
        let a = try await h.journal.foodShelves()
        let b = try await h.journal.foodShelves()
        let seen = try #require(try await a.doc(.kitchenItems, id: "kitchen-1"))
        try await a.apply([.put(.kitchenItems, id: seen.id, body: item, basedOn: seen.rev, createdAtMs: 0)], action: "t")
        await #expect(throws: ShelfError.conflict) {
            try await b.apply([.put(.kitchenItems, id: seen.id, body: item, basedOn: seen.rev, createdAtMs: 0)], action: "t")
        }
        // A create over a document that exists, and a change to one another member deleted, are refused too.
        await #expect(throws: ShelfError.conflict) {
            try await b.apply([.put(.kitchenItems, id: seen.id, body: item, basedOn: nil, createdAtMs: 0)], action: "t")
        }
        await #expect(throws: ShelfError.conflict) {
            try await b.apply([.put(.kitchenItems, id: "gone", body: item, basedOn: 3, createdAtMs: 0)], action: "t")
        }
        #expect(try await b.doc(.kitchenItems, id: seen.id)?.rev == 2)
    }

    @Test func ticksLeaveTheEnvelopeAndRevAlone() async throws {
        let h = try await Household.make()
        let shelves = try await h.journal.foodShelves()
        let plan = h.home.collection("mealPlans").document("2026-11-02")
        let before = try await raw(plan)
        let ticks = JSONObject(["v": .int(1), "planAt": .int(1), "ticks": .array([])])
        try await shelves.putTicks(planID: "2026-11-02", ticks, action: "t")
        try await h.db.waitForPendingWrites()
        let after = try await raw(plan)
        #expect(after["sealed"] as? Data == before["sealed"] as? Data)
        #expect((after["rev"] as? NSNumber)?.int64Value == 1)
        #expect(after["updatedAt"] as? Timestamp == before["updatedAt"] as? Timestamp)
        #expect(try await shelves.doc(.mealPlans, id: "2026-11-02")?.ticks == ticks)
    }

    @Test func aCookOfSixteenDocumentsIsOneTransaction() async throws {
        let h = try await Household.make()
        let shelves = try await h.journal.foodShelves()
        let seen = try #require(try await shelves.doc(.kitchenItems, id: "kitchen-1"))
        let changes: [ShelfChange] =
            [.put(.kitchenItems, id: seen.id, body: item, basedOn: seen.rev, createdAtMs: 0)]
            + (1..<16).map { .put(.kitchenItems, id: "new-\($0)", body: item, basedOn: nil, createdAtMs: 1_793_655_600_000) }
        try await shelves.apply(changes, action: "cook")
        let all = try await shelves.read(.kitchenItems)
        #expect(all.count == 16)
        #expect(all.first { $0.id == seen.id }?.rev == 2)
        #expect(all.filter { $0.id.hasPrefix("new-") }.allSatisfy { $0.rev == 1 && $0.createdAtMs == 1_793_655_600_000 })
        await #expect(throws: ShelfError.tooMany) {
            try await shelves.apply((0..<17).map { .put(.kitchenItems, id: "more-\($0)", body: item, basedOn: nil, createdAtMs: 0) }, action: "t")
        }
        // A transaction that fails part-way writes nothing.
        await #expect(throws: ShelfError.conflict) {
            try await shelves.apply(
                [.put(.kitchenItems, id: "half", body: item, basedOn: nil, createdAtMs: 0), .delete(.kitchenItems, id: seen.id, basedOn: 1)],
                action: "t")
        }
        #expect(try await shelves.doc(.kitchenItems, id: "half") == nil)
    }

    @Test func theSwiftOnlyHouseholdShelvesWriteUnderTheirRules() async throws {
        let h = try await Household.make()
        let shelves = try await h.journal.foodShelves()
        let extras = MealExtras(meals: [(id: "2026-11-02.dinner.0badf00d", extra: MealExtra())])
        let spans = EveningSpans(atMs: 1, spans: [BusySpan(startMs: 10, endMs: 20)])
        try await shelves.apply(
            [
                .put(.mealExtras, id: "2026-11-02", body: extras.json, basedOn: nil, createdAtMs: 1_793_655_600_000),
                .put(.shopping, id: "shopping", body: ShoppingExtras().json, basedOn: nil, createdAtMs: 1),
                .put(.dinner, id: "dinner", body: DinnerSettings(minute: 1140).json, basedOn: nil, createdAtMs: 1),
                .put(.eveningSpans, id: h.uid, body: spans.json, basedOn: nil, createdAtMs: 1),
            ], action: "t")
        let spanDoc = h.home.collection("eveningSpans").document(h.uid)
        #expect(Set(try await raw(spanDoc).keys) == ["sealed", "createdAt", "updatedAt"])
        #expect(try await shelves.doc(.eveningSpans, id: h.uid).flatMap { EveningSpans.read(.object($0.body)) } == spans)
        #expect(try await shelves.doc(.dinner, id: "dinner").flatMap { DinnerSettings.read(.object($0.body)) }?.minute == 1140)
        let dinner = try #require(try await shelves.doc(.dinner, id: "dinner"))
        try await shelves.apply(
            [
                .put(.dinner, id: "dinner", body: DinnerSettings(minute: 1080).json, basedOn: dinner.rev, createdAtMs: 1),
                .put(.eveningSpans, id: h.uid, body: EveningSpans(atMs: 2, spans: []).json, basedOn: nil, createdAtMs: 1),
            ], action: "t")
        #expect(try await shelves.doc(.dinner, id: "dinner")?.rev == 2)
        try await shelves.apply([.delete(.eveningSpans, id: h.uid, basedOn: nil)], action: "t")
        #expect(try await spanDoc.getDocument(source: .server).exists == false)
        // A person's spend stays in their own account while they are in a household.
        try await shelves.apply(
            [.put(.foodSpend, id: "shop-1", body: JSONObject(["v": .int(1)]), basedOn: nil, createdAtMs: 1_793_655_600_000)],
            action: "t")
        try await h.db.waitForPendingWrites()
        #expect(try await shelves.read(.foodSpend).map(\.id) == ["shop-1"])
    }

    @Test func theViewHearsTheHouseholdFromTheServer() async throws {
        let h = try await Household.make()
        let view = try #require(await firstView(h.store.foodShelvesView(journalKey: h.journalKey, sinceWeek: "2026-10-26")) {
            $0.fromServer && $0.home.shared
        })
        #expect(view[.kitchenItems].map(\.id) == ["kitchen-1"])
        #expect(view[.mealPlans].map(\.id) == ["2026-11-02"])
        #expect(view[.mealPlans].first?.rev == 1)
    }

    /// Typed one after another as fast as a thumb goes: every one rewrites the same list.
    @Test func itemsAddedAtOnceAllStayOnTheList() async throws {
        try await Emulators.warmUp()
        let app = try Emulators.app("quick-list")
        let uid = try await Emulators.signUp(app)
        let key = JournalKey.generate()
        let store = try FirestoreStore(handles: app, uid: uid, sealer: key.sealer, outboxDirectory: tempDir("quick-list"))
        let journal = FirestoreJournal(store, journalKey: key)
        let runner = ActionRunner(journal: journal, sealer: key.sealer)
        let names = ["bread", "butter", "eggs", "milk", "tea"]
        try await withThrowingTaskGroup(of: Void.self) { group in
            for name in names {
                group.addTask {
                    let ctx = ActionContext(person: uid, timeZone: TimeZone(identifier: "Europe/London")!, now: Date(), via: .sheet)
                    let r = try await runner.run(ShoppingAdd.self, .init(name: name), ctx: ctx)
                    #expect(r.outcome == .applied, "\(r.words)")
                }
            }
            try await group.waitForAll()
        }
        let list = try #require(try await journal.foodShelves().read(.shopping).first)
        #expect(Set((list.body["lines"]?.array ?? []).compactMap { $0.object?["name"]?.string }) == Set(names))
    }

    @Test func aPersonAloneWritesPlainDocumentsAsTheFrozenAppDoes() async throws {
        try await Emulators.warmUp()
        let app = try Emulators.app("alone")
        let uid = try await Emulators.signUp(app)
        let journalKey = JournalKey.generate()
        let store = try FirestoreStore(handles: app, uid: uid, sealer: journalKey.sealer, outboxDirectory: tempDir("alone-outbox"))
        let shelves = try await FirestoreJournal(store, journalKey: journalKey).foodShelves()
        #expect(shelves.home == .own(uid: uid))
        let monday = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 14))!
        let mondayMs = Int64(monday.timeIntervalSince1970 * 1000)
        try await shelves.apply(
            [
                .put(.kitchenItems, id: "k1", body: item, basedOn: nil, createdAtMs: 1_793_655_600_000),
                .put(.mealPlans, id: "plan-1", body: item, basedOn: nil, createdAtMs: mondayMs),
                .put(.mealExtras, id: "plan-1", body: MealExtras().json, basedOn: nil, createdAtMs: mondayMs),
                .put(.shopping, id: uid, body: ShoppingExtras().json, basedOn: nil, createdAtMs: 1),
            ], action: "t")
        try await shelves.putTicks(planID: "plan-1", JSONObject(["v": .int(1)]), action: "t")
        var changed = item
        changed["amount"] = .double(100)
        try await shelves.apply([.put(.kitchenItems, id: "k1", body: changed, basedOn: nil, createdAtMs: 0)], action: "t")
        try await app.firestore.waitForPendingWrites()

        let k1 = try await raw(app.firestore.collection("kitchenItems").document("k1"))
        #expect(Set(k1.keys) == ["sealed", "ownerID", "createdAt"])
        #expect((k1["createdAt"] as? Timestamp)?.seconds == 1_793_655_600)
        let plan = try await raw(app.firestore.collection("mealPlans").document("plan-1"))
        #expect(Set(plan.keys) == ["sealed", "ownerID", "createdAt", "ticks"])
        #expect((plan["createdAt"] as? Timestamp)?.dateValue() == monday)
        #expect(try await shelves.doc(.kitchenItems, id: "k1")?.body["amount"] == .double(100))
        #expect(try await shelves.doc(.mealPlans, id: "plan-1")?.ticks == JSONObject(["v": .int(1)]))
        #expect(try await shelves.read(.shopping).map(\.id) == [uid])
        #expect(try await shelves.read(.mealExtras).map(\.id) == ["plan-1"])

        let view = try #require(await firstView(store.foodShelvesView(journalKey: journalKey, sinceWeek: "2026-12-07")) {
            $0.fromServer
        })
        #expect(view.home == .own(uid: uid))
        #expect(view[.mealPlans].map(\.id) == ["plan-1"])
        #expect(view[.shopping].map(\.id) == [uid])

        try await shelves.apply([.delete(.kitchenItems, id: "k1", basedOn: nil)], action: "t")
        try await app.firestore.waitForPendingWrites()
        #expect(try await shelves.read(.kitchenItems).isEmpty)
        // A household's shelves have no place in a person's own account.
        await #expect(throws: ShelfError.noShelf) {
            try await shelves.apply([.put(.dinner, id: "dinner", body: DinnerSettings(minute: 1).json, basedOn: nil, createdAtMs: 1)], action: "t")
        }
    }
}
