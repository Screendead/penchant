@preconcurrency import FirebaseAuth
@preconcurrency import FirebaseFirestore
import Foundation
import Store
import Testing

@testable import StoreFirebase

// Against the Auth and Firestore emulators under master's firestore.rules (tools/store-emulator-tests.sh). Each
// test signs up its own account on its own Firebase app.

private let day = DayKey(year: 2026, month: 12, day: 18)!

private func outboxDir() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("store-outbox-\(UUID().uuidString)")
}

/// Every write kind, in an order the rules can take one at a time (the habit lands before its entries).
private func everyWrite(uid: String, sealer: Sealer, habit: String) throws -> [DocumentWrite] {
    var h = Habit(id: habit, ownerID: uid, name: "Coffee", unit: .drink, category: .caffeine)
    h.line = HabitLine(amount: 3, period: .day)
    var content = EntryContent(JSONObject(), keepRest: true)
    content.note = "after lunch"
    content.loggedVia = .oneTap
    let at = Date()
    let e1 = "e1-\(habit)"
    let e2 = "e2-\(habit)"
    return [
        try Writes.createHabit(h, sealer: sealer),
        try Writes.updateHabit(h, sealer: sealer),
        Writes.archiveHabit(id: habit, archived: true),
        Writes.archiveHabit(id: habit, archived: false),
        try Writes.createEntry(
            id: e1, ownerID: uid, viceID: habit, measure: Measure.whole(2).stored(), createdAt: at, content: content,
            sealer: sealer),
        try Writes.createEntry(
            id: e2, ownerID: uid, viceID: habit, measure: Measure.fine(0.5).stored(), createdAt: at, content: content,
            sealer: sealer),
        try Writes.updateEntry(id: e1, measure: Measure.fine(1.5).stored(), createdAt: at, content: content, sealer: sealer),
        try Writes.setDayNote(ownerID: uid, day: day, content: DayNote.content(text: "Long day"), replacing: false, sealer: sealer),
        try Writes.setDayNote(ownerID: uid, day: day, content: DayNote.content(text: "Longer"), replacing: true, sealer: sealer),
        Writes.delete(.activities, id: e2),
    ]
}

/// Waits until the store has no write in flight; fails after `seconds`.
private func settled(_ store: FirestoreStore, seconds: Double = 10) async throws -> SyncState {
    let deadline = Date().addingTimeInterval(seconds)
    while Date() < deadline {
        let s = await store.state
        if case .waiting = s {
            try await Task.sleep(for: .milliseconds(50))
            continue
        }
        return s
    }
    Issue.record("writes still waiting after \(seconds) s")
    return await store.state
}

private func raw(_ db: Firestore, _ w: DocumentWrite, extra: Bool) async -> Int? {
    var data = FirestoreCoding.data(w)
    if extra { data["extra"] = true }
    let doc = db.collection(w.collection.rawValue).document(w.id)
    do {
        switch w.op {
        case .create: try await doc.setData(data)
        case .update: try await doc.updateData(data)
        case .delete: try await doc.delete()
        }
        return nil
    } catch {
        return (error as NSError).code
    }
}


final class Collected<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [T] = []
    private var ended = false
    func add(_ x: T) { lock.withLock { items.append(x) } }
    func end() { lock.withLock { ended = true } }
    var snapshot: (items: [T], ended: Bool) { lock.withLock { (items, ended) } }
}

/// What `stream` yields until `done` holds, it ends, or `seconds` pass; never waits longer.
private func collect<T: Sendable>(
    _ stream: AsyncStream<T>, seconds: Double = 10, until done: @escaping @Sendable ([T]) -> Bool = { _ in false }
) async -> (items: [T], ended: Bool) {
    let box = Collected<T>()
    let task = Task {
        for await x in stream { box.add(x) }
        box.end()
    }
    let deadline = Date().addingTimeInterval(seconds)
    while Date() < deadline {
        let s = box.snapshot
        if s.ended || done(s.items) { break }
        try? await Task.sleep(for: .milliseconds(50))
    }
    task.cancel()
    return box.snapshot
}

@Suite(.enabled(if: Emulators.enabled), .serialized, .timeLimit(.minutes(3))) struct EmulatorStore {
    @Test func theRulesAcceptEveryWriteTheStoreMakes() async throws {
        try await Emulators.warmUp()
        let h = try Emulators.app("accept")
        let uid = try await Emulators.signUp(h)
        let key = JournalKey.generate()
        let store = try FirestoreStore(handles: h, uid: uid, sealer: key.sealer, outboxDirectory: outboxDir())
        for w in try everyWrite(uid: uid, sealer: key.sealer, habit: "h-\(uid)") {
            try await store.apply(w, action: "\(w.op) \(w.collection)")
            let s = try await settled(store)
            #expect(s == .idle, "\(w.op) \(w.collection.rawValue) did not land")
        }
        #expect(store.ledger().isEmpty)
        // The key record, as the key directory writes it, in a transaction.
        let record = KeyRecord(journalKey: key, recoveryKey: .generate(), uid: uid, now: Date())
        let kept = try await FirestoreKeyDirectory(h.firestore).createIfAbsent(uid: uid, record)
        #expect(kept == record)
        #expect(try await FirestoreKeyDirectory(h.firestore).fetch(uid: uid)?.keyID == key.keyID)
        try await store.apply(Writes.delete(.vices, id: "h-\(uid)"), action: "habit.delete")
        #expect(try await settled(store) == .idle)
    }

    @Test func theRulesRefuseEachWriteWithOneFieldMore() async throws {
        try await Emulators.warmUp()
        let h = try Emulators.app("extra")
        let uid = try await Emulators.signUp(h)
        let sealer = JournalKey.generate().sealer
        let denied = FirestoreErrorCode.permissionDenied.rawValue
        for w in try everyWrite(uid: uid, sealer: sealer, habit: "x-\(uid)") {
            if w.op != .delete {
                #expect(await raw(h.firestore, w, extra: true) == denied, "\(w.op) \(w.collection.rawValue) + extra")
            }
            // The same write as the store makes it lands, so the next one has what it needs.
            #expect(await raw(h.firestore, w, extra: false) == nil, "\(w.op) \(w.collection.rawValue)")
        }
        let record = Writes.keyRecord(uid: uid, KeyRecord(journalKey: .generate(), recoveryKey: .generate(), uid: uid, now: Date()))
        #expect(await raw(h.firestore, record, extra: true) == denied)
        #expect(await raw(h.firestore, record, extra: false) == nil)
    }

    @Test func aWriteTheServerRefusesIsReportedNotDropped() async throws {
        try await Emulators.warmUp()
        let h = try Emulators.app("refused")
        let uid = try await Emulators.signUp(h)
        let sealer = JournalKey.generate().sealer
        let store = try FirestoreStore(handles: h, uid: uid, sealer: sealer, outboxDirectory: outboxDir())
        // An entry for a habit that does not exist: the rules' ownsVice() refuses it.
        let orphan = try Writes.createEntry(
            id: "orphan", ownerID: uid, viceID: "no-such-habit", measure: Measure.whole(1).stored(), createdAt: Date(),
            content: EntryContent(JSONObject(), keepRest: true), sealer: sealer)
        try await store.apply(orphan, action: "entry.log")
        guard case .refused(let refusals) = try await settled(store) else {
            Issue.record("the refused write was not reported")
            return
        }
        #expect(refusals.map(\.code) == [.refusedByServer])
        #expect(refusals.first?.line.action == "entry.log")
        await store.dismiss(refusals[0])
        #expect(await store.state == .idle)
        // A create for someone else never leaves the device.
        let foreign = try Writes.createHabit(Habit(id: "f", ownerID: "someone-else", name: "x", unit: .item, category: .other), sealer: sealer)
        await #expect(throws: WriteRefusal.badShape) { try await store.apply(foreign, action: "habit.add") }
    }

    @Test func streamsShowPendingThenAcknowledgedAndOpenTheContent() async throws {
        try await Emulators.warmUp()
        let h = try Emulators.app("streams")
        let uid = try await Emulators.signUp(h)
        let sealer = JournalKey.generate().sealer
        let store = try FirestoreStore(handles: h, uid: uid, sealer: sealer, outboxDirectory: outboxDir())
        let stream = store.habits()
        let added = Task {
            try await Task.sleep(for: .milliseconds(300))
            try await store.apply(
                Writes.createHabit(Habit(id: "s-\(uid)", ownerID: uid, name: "Tea", unit: .item, category: .caffeine), sealer: sealer),
                action: "habit.add")
        }
        let seen = await collect(stream) { states in
            states.contains { if case .rows(let r, _) = $0 { r.first.map { !$0.pending } ?? false } else { false } }
        }
        try await added.value
        let rows = seen.items.compactMap { if case .rows(let r, _) = $0 { r.first } else { nil } }
        #expect(rows.allSatisfy { $0.value.name == "Tea" && !$0.value.locked })
        let sawPending = rows.contains { $0.pending }
        let sawAcknowledged = rows.contains { !$0.pending }
        #expect(sawPending && sawAcknowledged)
    }

    @Test func oneUsersRowsNeverReachTheNextUsersStore() async throws {
        try await Emulators.warmUp()
        let h = try Emulators.app("isolation")
        let first = try await Emulators.signUp(h)
        let sealer = JournalKey.generate().sealer
        let a = try FirestoreStore(handles: h, uid: first, sealer: sealer, outboxDirectory: outboxDir())
        try await a.apply(
            Writes.createHabit(Habit(id: "a-\(first)", ownerID: first, name: "Mine", unit: .item, category: .other), sealer: sealer),
            action: "habit.add")
        #expect(try await settled(a) == .idle)
        let aStream = a.habits()
        try AccountAuth(h).signOut()
        let after = await collect(aStream)
        #expect(after.ended, "the first user's listener kept running after sign-out")

        let second = try await Emulators.signUp(h)
        let b = try FirestoreStore(handles: h, uid: second, sealer: JournalKey.generate().sealer, outboxDirectory: outboxDir())
        let seen = await collect(b.habits(), seconds: 3) { $0.count >= 2 }
        let rows = seen.items.flatMap { if case .rows(let r, _) = $0 { r } else { [] } }
        #expect(!seen.items.isEmpty)
        #expect(rows.isEmpty, "the second user saw the first user's habits")
    }

    @Test func aWriteQueuedOfflineLandsAfterFirestoreIsTornDownAndReopened() async throws {
        // The kill itself is M0's probe on a Simulator; here the same app's Firestore is terminated with the write
        // queued and a new instance is opened on the same disk cache.
        let name = "kill-\(UUID().uuidString.prefix(8))"
        let h = try FirebaseSetup.configure(Emulators.target, options: Emulators.options(), name: name, persistent: true)
        let uid = try await Emulators.signUp(h)
        let sealer = JournalKey.generate().sealer
        let dir = outboxDir()
        let store = try FirestoreStore(handles: h, uid: uid, sealer: sealer, outboxDirectory: dir)
        try await h.firestore.disableNetwork()
        let id = "k-\(uid)"
        try await store.apply(
            Writes.createHabit(Habit(id: id, ownerID: uid, name: "Queued", unit: .item, category: .other), sealer: sealer),
            action: "habit.add")
        #expect(await store.state == .waiting(1))
        try await h.firestore.terminate()

        let reopened = try FirebaseSetup.configure(Emulators.target, options: Emulators.options(), name: name, persistent: true)
        let again = try FirestoreStore(handles: reopened, uid: uid, sealer: sealer, outboxDirectory: dir)
        #expect(again.ledger().map(\.id) == [id])
        await again.reconcile()
        #expect(await again.state == .idle)
        #expect(again.ledger().isEmpty)
        let found = try await reopened.firestore.collection("vices").whereField("ownerID", isEqualTo: uid)
            .getDocuments(source: .server)
        #expect(found.documents.map(\.documentID) == [id])
    }

    @Test func aWriteRefusedWhileTheAppWasNotRunningIsReportedAtLaunch() async throws {
        let name = "late-\(UUID().uuidString.prefix(8))"
        let h = try FirebaseSetup.configure(Emulators.target, options: Emulators.options(), name: name, persistent: true)
        let uid = try await Emulators.signUp(h)
        let sealer = JournalKey.generate().sealer
        let dir = outboxDir()
        let store = try FirestoreStore(handles: h, uid: uid, sealer: sealer, outboxDirectory: dir)
        try await h.firestore.disableNetwork()
        let content = EntryContent(JSONObject(), keepRest: true)
        // Refused by the rules (no such habit) once sent.
        try await store.apply(
            Writes.createEntry(
                id: "orphan-\(uid)", ownerID: uid, viceID: "no-such-habit", measure: Measure.whole(1).stored(),
                createdAt: Date(), content: content, sealer: sealer),
            action: "entry.log")
        // Logged, then undone: absent on the server, and rightly so.
        let habit = "u-\(uid)"
        try await store.apply(
            Writes.createHabit(Habit(id: habit, ownerID: uid, name: "Undo", unit: .item, category: .other), sealer: sealer),
            action: "habit.add")
        try await store.apply(Writes.delete(.vices, id: habit), action: "habit.delete")
        try await h.firestore.terminate()

        let reopened = try FirebaseSetup.configure(Emulators.target, options: Emulators.options(), name: name, persistent: true)
        let again = try FirestoreStore(handles: reopened, uid: uid, sealer: sealer, outboxDirectory: dir)
        await again.reconcile()
        guard case .refused(let refusals) = await again.state else {
            Issue.record("the refused write was lost across the restart")
            return
        }
        #expect(refusals.map(\.code) == [.notLanded])
        #expect(refusals.map(\.line.action) == ["entry.log"])
        #expect(again.ledger().isEmpty)
    }

    /// Lines left by a run that ended before the server took the writes: what the server still holds says which were lost.
    @Test func anEditOrDeleteTheServerNeverTookIsReportedAtLaunch() async throws {
        let h = try Emulators.app("lost")
        let uid = try await Emulators.signUp(h)
        let sealer = JournalKey.generate().sealer
        let dir = outboxDir()
        let store = try FirestoreStore(handles: h, uid: uid, sealer: sealer, outboxDirectory: dir)
        func habit(_ id: String, _ name: String) -> Habit { Habit(id: "\(id)-\(uid)", ownerID: uid, name: name, unit: .item, category: .other) }
        for id in ["lost", "landed", "kept", "gone"] {
            try await store.apply(Writes.createHabit(habit(id, "Before"), sealer: sealer), action: "habit.create")
        }
        #expect(try await settled(store) == .idle)
        let stored = Dictionary(
            uniqueKeysWithValues: try await h.firestore.collection("vices").whereField("ownerID", isEqualTo: uid)
                .getDocuments(source: .server).documents.map { ($0.documentID, FirestoreCoding.document($0)) })
        let edit = try Writes.updateHabit(habit("landed", "After"), sealer: sealer)
        try await store.apply(edit, action: "habit.edit")
        try await store.apply(Writes.delete(.vices, id: "gone-\(uid)"), action: "habit.delete")
        #expect(try await settled(store) == .idle)

        let left = try Outbox(directory: dir, uid: uid, sealer: sealer)
        try left.append(
            Writes.updateHabit(habit("lost", "After"), sealer: sealer), action: "lost", replacing: stored["lost-\(uid)"])
        try left.append(edit, action: "landed", replacing: stored["landed-\(uid)"])
        try left.append(Writes.delete(.vices, id: "kept-\(uid)"), action: "kept")
        try left.append(Writes.delete(.vices, id: "gone-\(uid)"), action: "gone")
        let again = try FirestoreStore(handles: h, uid: uid, sealer: sealer, outboxDirectory: dir)
        await again.reconcile()
        guard case .refused(let refusals) = await again.state else {
            Issue.record("nothing was reported")
            return
        }
        #expect(refusals.map(\.line.action) == ["lost", "kept"])
        #expect(refusals.allSatisfy { $0.code == .notLanded })
        #expect(again.ledger().isEmpty)
    }

    /// An entry from before the live window: no listen holds it, but the edit's own check read it.
    @Test func anEditOfAnEntryNoListShowsCanStillBeToldLost() async throws {
        let h = try Emulators.app("old-edit", persistent: true)
        let uid = try await Emulators.signUp(h)
        let sealer = JournalKey.generate().sealer
        let store = try FirestoreStore(handles: h, uid: uid, sealer: sealer, outboxDirectory: outboxDir())
        try await store.apply(
            Writes.createHabit(Habit(id: "o-\(uid)", ownerID: uid, name: "Tea", unit: .item, category: .other), sealer: sealer),
            action: "habit.create")
        try await store.apply(
            Writes.createEntry(
                id: "old-\(uid)", ownerID: uid, viceID: "o-\(uid)", measure: Measure.whole(1).stored(),
                createdAt: Date(timeIntervalSince1970: 1_700_000_000), content: EntryContent(JSONObject(), keepRest: true), sealer: sealer),
            action: "entry.log")
        #expect(try await settled(store) == .idle)
        try await h.firestore.disableNetwork()
        _ = try await store.currentEntry(id: "old-\(uid)")
        try await store.apply(
            Writes.updateEntry(id: "old-\(uid)", measure: Measure.whole(3).stored(), sealer: sealer), action: "entry.edit")
        #expect(store.ledger().first?.replaced != nil)
    }

    /// An answer given again is a delete and a create of one document, which a batch's rules would refuse.
    @Test func aDocumentReplacedLandsAndIsWhollyHeldHereFirst() async throws {
        let h = try Emulators.app("replaced")
        let uid = try await Emulators.signUp(h)
        let sealer = JournalKey.generate().sealer
        let store = try FirestoreStore(handles: h, uid: uid, sealer: sealer, outboxDirectory: outboxDir())
        func answer(_ urge: Int64) throws -> DocumentWrite {
            try Writes.createRecord(
                .checkIns, id: "\(uid)_1797000000000", ownerID: uid, createdAt: Date(),
                content: JSONObject([
                    "strength": .int(urge), "promptedAt": .int(1_797_000_000_000), "zone": .string("Europe/London"),
                    "answeredVia": .string("sheet"),
                ]), sealer: sealer)
        }
        try await store.apply([try answer(1)], action: "checkIn.answer")
        #expect(try await settled(store) == .idle)
        try await store.apply(
            [Writes.delete(.checkIns, id: "\(uid)_1797000000000"), try answer(4)], action: "checkIn.answer")
        #expect(store.ledger().count == 2)
        #expect(try await settled(store) == .idle)
        let record = try #require(try await store.currentRecord(.checkIns, id: "\(uid)_1797000000000"))
        #expect(record.opened?["strength"] == .int(4))
    }

    @Test func aBatchLandsWholeOrNotAtAll() async throws {
        let h = try Emulators.app("batch")
        let uid = try await Emulators.signUp(h)
        let sealer = JournalKey.generate().sealer
        let store = try FirestoreStore(handles: h, uid: uid, sealer: sealer, outboxDirectory: outboxDir())
        let habit = try Writes.createHabit(
            Habit(id: "b-\(uid)", ownerID: uid, name: "Tea", unit: .item, category: .other), sealer: sealer)
        // Refused by the rules (no such habit).
        let entry = try Writes.createEntry(
            id: "b-entry-\(uid)", ownerID: uid, viceID: "no-such-habit", measure: Measure.whole(1).stored(),
            createdAt: Date(), content: EntryContent(JSONObject(), keepRest: true), sealer: sealer)
        try await store.apply([habit, entry], action: "meal.countAs")
        guard case .refused(let refusals) = try await settled(store) else {
            Issue.record("the batch was not refused")
            return
        }
        #expect(refusals.count == 1 && store.ledger().isEmpty)
        let found = try await h.firestore.collection("vices").whereField("ownerID", isEqualTo: uid).getDocuments(source: .server)
        #expect(found.documents.isEmpty)
        for r in refusals { await store.dismiss(r) }
        try await store.apply([habit, Writes.setDayNote(
            ownerID: uid, day: DayKey(year: 2026, month: 12, day: 1)!, content: JSONObject(["text": .string("x")]), replacing: false, sealer: sealer)], action: "two")
        #expect(try await settled(store) == .idle)
    }

    @Test func keysResolveAgainstTheServerRecord() async throws {
        try await Emulators.warmUp()
        let h = try Emulators.app("keys")
        let uid = try await Emulators.signUp(h)
        let directory = FirestoreKeyDirectory(h.firestore)
        let phone = MemoryJournalKeyStore()
        guard case .ready(let made) = try await KeyResolver(store: phone, directory: directory, unpublished: MemoryUnpublishedKeys()).resolve(uid: uid) else {
            Issue.record("no key made")
            return
        }
        let mac = MemoryJournalKeyStore()
        let resolver = KeyResolver(store: mac, directory: directory, unpublished: MemoryUnpublishedKeys())
        guard case .needsRecovery(let record, _) = try await resolver.resolve(uid: uid) else {
            Issue.record("the second device did not ask for the recovery key")
            return
        }
        let unlocked = try resolver.unlock(uid: uid, record: record, recoveryKey: made.recoveryKey!)
        #expect(unlocked?.journalKey == made.journalKey)
        // A second device racing to publish keeps the first key.
        let racing = KeyRecord(journalKey: .generate(), recoveryKey: .generate(), uid: uid, now: Date())
        #expect(try await directory.createIfAbsent(uid: uid, racing).keyID == made.journalKey.keyID)
    }

    #if os(iOS)
        @Test func theKeychainItemIsTheFlutterAppsLayout() throws {
            let store = KeychainJournalKeyStore()
            let uid = "keychain-test-\(UUID().uuidString.prefix(8))"
            defer { try? store.delete(uid: uid) }
            let k = JournalKey.generate()
            let r = RecoveryKey.generate()
            // Written raw as flutter_secure_storage writes it, then read through the store.
            let add: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: KeyItem.service,
                kSecAttrAccount as String: KeyItem.account(uid: uid), kSecAttrSynchronizable as String: true,
                kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
                kSecValueData as String: KeyItem.encode(journalKey: k, recoveryKey: r),
            ]
            #expect(SecItemAdd(add as CFDictionary, nil) == errSecSuccess)
            let read = try #require(try store.read(uid: uid))
            #expect(read.journalKey == k && read.recoveryKey == r)
            #expect(throws: KeyStoreError.conflict) { try store.save(uid: uid, journalKey: .generate(), recoveryKey: nil) }
            #expect(try store.uidsWithKeys().contains(uid))
            try store.delete(uid: uid)
            #expect(try store.read(uid: uid) == nil)
            #expect(try store.save(uid: uid, journalKey: k, recoveryKey: r).journalKey == k)
            #expect(try store.read(uid: uid)?.journalKey == k)
        }
    #endif
}
