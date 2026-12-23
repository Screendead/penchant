@preconcurrency import FirebaseAuth
@preconcurrency import FirebaseFirestore
import Foundation
import Store
import Testing

import StoreFirebase

// Sign-out teardown, "Start a new journal" and the key rechecks, against the emulators
// (tools/store-emulator-tests.sh).

private func deviceRoot(_ uid: String) -> (root: URL, outbox: URL) {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("store-device-\(UUID().uuidString)")
    return (root, root.appendingPathComponent(uid).appendingPathComponent("outbox"))
}

private func waitIdle(_ store: FirestoreStore) async throws {
    let deadline = Date().addingTimeInterval(10)
    while Date() < deadline {
        if await store.state == .idle { return }
        try await Task.sleep(for: .milliseconds(50))
    }
    Issue.record("writes still waiting")
}

private func habit(_ uid: String, _ sealer: Sealer) throws -> DocumentWrite {
    try Writes.createHabit(Habit(id: "h-\(uid)", ownerID: uid, name: "Tea", unit: .drink, category: .caffeine), sealer: sealer)
}

private func cached(_ db: Firestore, owner: String) async throws -> Int {
    try await db.collection(StoreCollection.vices.rawValue).whereField("ownerID", isEqualTo: owner)
        .getDocuments(source: .cache).count
}

@Suite(.enabled(if: Emulators.enabled), .serialized, .timeLimit(.minutes(1))) struct EmulatorSignOutAndKeys {
    init() async throws { try await Emulators.warmUp() }

    @Test func signOutEndsStreamsClearsTheCacheAndDeletesTheDeviceFiles() async throws {
        let name = "signout-\(UUID().uuidString.prefix(8))"
        let h = try FirebaseSetup.configure(Emulators.target, options: Emulators.options(), name: name, persistent: true)
        let uid = try await Emulators.signUp(h)
        let sealer = JournalKey.generate().sealer
        let (root, outbox) = deviceRoot(uid)
        let store = try FirestoreStore(handles: h, uid: uid, sealer: sealer, outboxDirectory: outbox)
        let other = root.appendingPathComponent(uid).appendingPathComponent("need-state")
        try Data("sealed".utf8).write(to: other)

        let ended = Task { () -> Bool in
            for await _ in store.habits() {}
            return true
        }
        try await store.apply(try habit(uid, sealer), action: "habit.create")
        try await waitIdle(store)
        #expect(try await cached(h.firestore, owner: uid) == 1)

        let cleared = try await store.signOut(deviceFiles: root)
        #expect(cleared)
        #expect(await ended.value)
        #expect(h.auth.currentUser == nil)
        #expect(!FileManager.default.fileExists(atPath: root.path))
        await #expect(throws: StoreClosed.self) { try await store.apply(try habit(uid, sealer), action: "habit.create") }
        // A stream asked for after sign-out ends at once.
        for await _ in store.habits() { Issue.record("a closed store yielded") }

        // The next sign-in on this app gets a fresh Firestore whose cache holds nothing of the first person's.
        let next = try FirebaseSetup.configure(Emulators.target, options: Emulators.options(), name: name, persistent: true)
        _ = try await Emulators.signUp(next)
        #expect(try await cached(next.firestore, owner: uid) == 0)
    }

    @Test func offlineSignOutWarnsByCountThenDiscardsWhenAsked() async throws {
        let h = try Emulators.app("signout-offline", persistent: true)
        let uid = try await Emulators.signUp(h)
        let sealer = JournalKey.generate().sealer
        let (root, outbox) = deviceRoot(uid)
        let store = try FirestoreStore(handles: h, uid: uid, sealer: sealer, outboxDirectory: outbox)
        try await h.firestore.disableNetwork()
        try await store.apply(try habit(uid, sealer), action: "habit.create")

        let started = Date()
        await #expect(throws: SignOutError.unsynced(1)) {
            try await store.signOut(deviceFiles: root, wait: .milliseconds(500))
        }
        #expect(Date().timeIntervalSince(started) < 5)
        #expect(h.auth.currentUser?.uid == uid)
        #expect(store.ledger().count == 1)

        try await store.signOut(deviceFiles: root, discardUnsynced: true)
        #expect(h.auth.currentUser == nil)
        #expect(!FileManager.default.fileExists(atPath: root.path))
    }

    @Test func startANewJournalReplacesTheKeyAndLeavesTheOldDocumentsAlone() async throws {
        let h = try Emulators.app("new-journal")
        let uid = try await Emulators.signUp(h)
        let directory = FirestoreKeyDirectory(h.firestore)
        let first = MemoryJournalKeyStore()
        guard case .ready(let old) = try await KeyResolver(store: first, directory: directory, unpublished: MemoryUnpublishedKeys()).resolve(uid: uid) else {
            Issue.record("no key made")
            return
        }
        let store = try FirestoreStore(handles: h, uid: uid, sealer: old.journalKey.sealer, outboxDirectory: deviceRoot(uid).outbox)
        try await store.apply(try habit(uid, old.journalKey.sealer), action: "habit.create")
        try await waitIdle(store)
        let doc = h.firestore.collection(StoreCollection.vices.rawValue).document("h-\(uid)")
        let before = try await doc.getDocument(source: .server).data()?["sealed"] as? Data

        // This phone: another sign-in's key, none for this uid; the journal is locked.
        let here = MemoryJournalKeyStore()
        let someoneElse = try here.save(uid: "another-sign-in", journalKey: .generate(), recoveryKey: .generate())
        let resolver = KeyResolver(store: here, directory: directory, unpublished: MemoryUnpublishedKeys())
        guard case .needsRecovery(let locked, _) = try await resolver.resolve(uid: uid) else {
            Issue.record("not locked")
            return
        }
        let made = try await resolver.startNewJournal(uid: uid, replacing: locked)

        let record = try #require(try await directory.fetch(uid: uid))
        #expect(record.keyID == made.journalKey.keyID)
        #expect(try JournalKey.unwrap(record.wrapped, recoveryKey: made.recoveryKey!, uid: uid) == made.journalKey)
        #expect(throws: SealFailure.self) { try JournalKey.unwrap(record.wrapped, recoveryKey: old.recoveryKey!, uid: uid) }
        #expect(try await resolver.resolve(uid: uid) == .ready(made))
        let after = try await doc.getDocument(source: .server).data()?["sealed"] as? Data
        #expect(before != nil && after == before)
        #expect(try here.read(uid: "another-sign-in") == someoneElse)
        // Run twice from the same unlock page, the second finds the record changed and refuses.
        await #expect(throws: KeyDirectoryError.changed) { try await resolver.startNewJournal(uid: uid, replacing: locked) }
        try await store.signOut(deviceFiles: deviceRoot(uid).root, discardUnsynced: true)
    }

    /// The household summary, a household plan's ticks and the consent go straight to Firestore's queue.
    @Test func signOutAsksWhenOnlyAWriteWithNoLineIsWaiting() async throws {
        let h = try Emulators.app("no-line")
        let uid = try await Emulators.signUp(h)
        let (root, outbox) = deviceRoot(uid)
        let store = try FirestoreStore(handles: h, uid: uid, sealer: JournalKey.generate().sealer, outboxDirectory: outbox)
        try await h.firestore.disableNetwork()
        h.firestore.collection("accountState").document(uid).setData(["ownerID": uid]) { _ in }
        #expect(store.ledger().isEmpty)
        await #expect(throws: SignOutError.unsynced(1)) { try await store.signOut(deviceFiles: root, wait: .milliseconds(300)) }
        #expect(h.auth.currentUser != nil)
        try await store.signOut(deviceFiles: root, discardUnsynced: true)
    }

    @Test func aLockedJournalOpensWhenTheKeychainDeliversTheKey() async throws {
        let h = try Emulators.app("rechecks")
        let uid = try await Emulators.signUp(h)
        let directory = FirestoreKeyDirectory(h.firestore)
        guard case .ready(let original) = try await KeyResolver(store: MemoryJournalKeyStore(), directory: directory, unpublished: MemoryUnpublishedKeys())
            .resolve(uid: uid)
        else {
            Issue.record("no key made")
            return
        }
        let here = MemoryJournalKeyStore()
        let stream = KeyResolver(store: here, directory: directory, unpublished: MemoryUnpublishedKeys())
            .watch(uid: uid, rechecks: { KeyResolver.rechecks(every: .milliseconds(200)) })
        var it = stream.makeAsyncIterator()
        guard case .needsRecovery = await it.next() else {
            Issue.record("not locked")
            return
        }
        try here.save(uid: uid, journalKey: original.journalKey, recoveryKey: original.recoveryKey)
        #expect(await it.next() == .ready(StoredKey(
            journalKey: original.journalKey, recoveryKey: original.recoveryKey, location: .synced)))
        #expect(await it.next() == nil)
    }
}
