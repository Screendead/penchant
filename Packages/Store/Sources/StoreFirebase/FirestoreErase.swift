@preconcurrency import FirebaseFirestore
import Foundation
import Store
import Synchronization

// Delete account on Firestore and this phone, with Auth's half in AccountAuthErase.swift: master's
// `Account.deleteAccount`, `_deleteOwned` and `_clearLocalCache`, step for step. Firebase docs read for it:
// firebase.google.com/docs/firestore/manage-data/delete-data (batched deletes; no client-side collection delete),
// /docs/firestore/query-data/get-data (Source.server fails offline instead of answering from the cache).

/// Where this sign-in's things sit on the phone.
public struct EraseFiles: Sendable {
    /// The outbox's folder, shared by every sign-in; only one sign-in's lines are ever in it.
    public let outbox: URL
    /// The sign-in's sealed device files.
    public let deviceFiles: URL

    public init(outbox: URL, deviceFiles: URL) {
        self.outbox = outbox
        self.deviceFiles = deviceFiles
    }
}

/// The erase door for one uid. Every query is bounded by that uid, never by whoever Auth holds now, and the account
/// step refuses to delete a different signed-in user.
public final class FirestoreEraseDoor: EraseDoor, @unchecked Sendable {
    let uid: String
    private let current: Mutex<Firestore>
    var db: Firestore { current.withLock { $0 } }
    let auth: AccountAuth
    let store: FirestoreStore?
    let files: EraseFiles
    let keys: any JournalKeyStore
    let reopen: @Sendable () -> Firestore
    let wipeApp: @Sendable ([EraseTable.DeviceItem]) async throws(EraseFailure) -> Void
    let wait: Duration
    /// How long the server has for one answer. Firestore keeps a write waiting for a connection for ever, and says nothing.
    let patience: Duration

    /// `store` is the open journal's, nil on a launch that resumes. `reopen` gives a new
    /// Firestore once this one has ended. `wipeApp` removes what only the app knows of.
    public init(
        handles: FirebaseHandles, uid: String, store: FirestoreStore?, files: EraseFiles, keys: any JournalKeyStore,
        wait: Duration = .seconds(5), patience: Duration = .seconds(30), reopen: @escaping @Sendable () -> Firestore,
        wipeApp: @escaping @Sendable ([EraseTable.DeviceItem]) async throws(EraseFailure) -> Void
    ) {
        self.uid = uid
        current = Mutex(store?.db ?? handles.firestore)
        auth = AccountAuth(handles)
        self.store = store
        self.files = files
        self.keys = keys
        self.wait = wait
        self.patience = patience
        self.reopen = reopen
        self.wipeApp = wipeApp
    }

    // MARK: Before anything is removed

    public func drain() async throws(EraseFailure) {
        if let store {
            let drained = await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
                let first = FirstOf(c)
                // The async form of waitForPendingWrites ignores cancellation, so it would outlast the timeout.
                db.waitForPendingWrites { error in first.resume(error == nil) }
                Task {
                    try? await Task.sleep(for: wait)
                    first.resume(false)
                }
            }
            // A coach state intent is not in Firestore's queue, so an empty queue does not cover it.
            let intents = store.outbox.intents().count
            if !drained || intents > 0 {
                // Firestore's queue also holds writes with no line in the outbox, such as the consent.
                throw .unsynced(max(1, store.outbox.lines().count + intents))
            }
        }
        // An empty queue answers at once offline; one read from the server proves the sweep can run.
        try await firestore(within: min(patience, .seconds(10))) { [self] in _ = try await db.collection("keys").document(uid).getDocument(source: .server) }
    }

    public func revokeApple(authorizationCode: String) async throws(EraseFailure) {
        try await auth.revokeApple(authorizationCode: authorizationCode)
    }

    // MARK: The server

    public func leaveHouseholds() async throws(EraseFailure) {
        for id in MadeInvites.ids(uid) {
            try await firestore { [self] in
                let invite = db.collection("householdInvites").document(id)
                // One used or cancelled is gone, and the rules refuse to delete what is not there.
                guard try await invite.getDocument(source: .server).get("createdBy") as? String == uid else { return }
                try await invite.delete()
            }
        }
        let hids = try await firestore { [self] in
            try await db.collection("households").whereField("members", arrayContains: uid).getDocuments(source: .server)
                .documents.map(\.documentID)
        }
        guard !hids.isEmpty else { return }
        // Leaving by id with nothing opened touches no household key; the door only needs one to open a household.
        let door = FirestoreHouseholdDoor(
            uid: uid, db: db, journalKey: JournalKey.generate(), timeZone: .current, now: { Date() })
        for hid in hids {
            try await inTime(patience) { () async throws(EraseFailure) in
                do throws(HouseholdRefusal) { try await door.leave(hid: hid, opened: nil) } catch {
                    throw error == .offline ? EraseFailure.offline : .failed
                }
            }
        }
    }

    public func deletePage(of collection: String, limit: Int) async throws(EraseFailure) -> Int {
        try await firestore { [self] in
            let page = try await db.collection(collection).whereField("ownerID", isEqualTo: uid).limit(to: limit)
                .getDocuments(source: .server).documents
            guard !page.isEmpty else { return 0 }
            let batch = db.batch()
            for doc in page { batch.deleteDocument(doc.reference) }
            try await batch.commit()
            return page.count
        }
    }

    public func countLeft(in collection: String) async throws(EraseFailure) -> Int {
        try await firestore { [self] in
            let all = db.collection(collection)
            let theirs = collection == "households"
                ? all.whereField("members", arrayContains: uid) : all.whereField("ownerID", isEqualTo: uid)
            return try await theirs.count.getAggregation(source: .server).count.intValue
        }
    }

    public func startFresh() async throws(EraseFailure) {
        try await clearCache()
        let next = reopen()
        current.withLock { $0 = next }
    }

    public func deleteKey() async throws(EraseFailure) {
        try await firestore { [self] in
            let batch = db.batch()
            // The server's monthly summary carries no `ownerID`, so no page of the sweep finds it.
            for name in ["keys", "summaries"] { batch.deleteDocument(db.collection(name).document(uid)) }
            try await batch.commit()
        }
    }

    public func deleteAccount() async throws(EraseFailure) { try await auth.deleteUser(uid: uid) }

    // MARK: This phone

    public func wipeDevice(_ items: [EraseTable.DeviceItem]) async throws(EraseFailure) {
        let fm = FileManager.default
        for item in items {
            switch item {
            case .firestoreCache:
                try await clearCache()
            case .outbox:
                if fm.fileExists(atPath: files.outbox.path) {
                    do { try fm.removeItem(at: files.outbox) } catch { throw .failed }
                }
            case .sealedDeviceFiles:
                if fm.fileExists(atPath: files.deviceFiles.path) {
                    do { try fm.removeItem(at: files.deviceFiles) } catch { throw .failed }
                }
            case .keychainItem:
                do { try keys.delete(uid: uid) } catch { throw .failed }
            case .diagnosticsLog, .settings, .appLockSetting, .widgetSnapshot, .watchContext, .looseFiles, .notifications,
                .screenTime:
                break
            }
        }
        try await wipeApp(items)
    }

    private func clearCache() async throws(EraseFailure) {
        store?.streams.close()
        // clearPersistence runs only on a terminated instance; both are no-ops when already done.
        let db = db
        do {
            EndedFirestores.end(db)
            try await db.terminate()
            try await db.clearPersistence()
        } catch { throw .failed }
    }

    // MARK: Errors

    static func firestoreFailure(_ error: Error) -> EraseFailure {
        let e = error as NSError
        guard e.domain == FirestoreErrorDomain else { return .failed }
        switch FirestoreErrorCode.Code(rawValue: e.code) {
        case .unavailable, .deadlineExceeded: return .offline
        default: return .failed
        }
    }

    private func firestore<T>(within limit: Duration? = nil, _ body: @escaping () async throws -> T) async throws(EraseFailure) -> T {
        try await inTime(limit ?? patience) { () async throws(EraseFailure) in
            do { return try await body() } catch { throw Self.firestoreFailure(error) }
        }
    }

    /// `ask`'s answer, or `offline` when none comes. What was asked is not taken back: a delete that lands later was wanted.
    private func inTime<T>(_ limit: Duration, _ ask: @escaping () async throws(EraseFailure) -> T) async throws(EraseFailure) -> T {
        nonisolated(unsafe) let ask = ask
        let answer: Result<Answer<T>, EraseFailure> = await withCheckedContinuation { c in
            let once = Mutex(Optional(c))
            let say = { @Sendable (r: Result<Answer<T>, EraseFailure>) in once.withLock { $0.take() }?.resume(returning: r) }
            Task {
                do throws(EraseFailure) { say(.success(Answer(value: try await ask()))) } catch { say(.failure(error)) }
            }
            Task {
                try? await Task.sleep(for: limit)
                say(.failure(.offline))
            }
        }
        return try answer.get().value
    }

    private struct Answer<T>: @unchecked Sendable { let value: T }
}
