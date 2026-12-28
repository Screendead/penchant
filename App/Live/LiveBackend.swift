import Actions
import ActionsFirebase
@preconcurrency import FirebaseCore
@preconcurrency import FirebaseFirestore
import Foundation
import Store
import StoreFirebase

/// The Firebase backend: the local emulators under `demo-tracker` in a debug build (the Simulator and the tests),
/// production in any other. Each build compiles in only its own side, and `FirebaseSetup` refuses an emulator target on
/// a project that is not `demo-`.
struct LiveBackend: Backend {
    let firebase: LiveFirebase
    let auth: AccountAuth
    let files: URL
    let gone = GoneCheck()

    var handles: FirebaseHandles { firebase.handles }
    var resolver: KeyResolver {
        KeyResolver(
            store: KeychainJournalKeyStore(),
            directory: FirestoreKeyDirectory(handles.firestore, gone: { [auth, files, gone] in await gone.check(auth, files: files) }),
            unpublished: DefaultsUnpublishedKeys())
    }

    static func forThisBuild() -> LiveBackend? {
        #if DEBUG
            emulators()
        #else
            production()
        #endif
    }

    #if DEBUG
        static func emulators(host: String = "127.0.0.1") -> LiveBackend? {
            // The Flutter app's emulator ids (lib/firebase_init.dart): Firebase Auth keeps the signed-in user under a
            // keychain service named for the app id, so only the same id opens signed in after an install over it.
            let options = FirebaseOptions(
                googleAppID: "1:000000000000:ios:0000000000000000", gcmSenderID: "000000000000")
            options.projectID = "demo-tracker"
            // Not a real key. Firebase Installations, which Crashlytics starts, aborts on a key that does not look like
            // one (39 characters starting with A).
            options.apiKey = "AdemoKeyForTheLocalEmulatorsOnly0000000"
            return configured(.emulators(host: host, firestorePort: 8080, authPort: 9099), options: options)
        }
    #else
        /// The Flutter app's own registration, from the bundled `GoogleService-Info.plist` (a copy of its file, kept out
        /// of debug bundles): Auth keeps the signed-in user under the Google app id, so any other app id signs the
        /// person out on upgrade.
        static func production() -> LiveBackend? { configured(.production, options: nil) }
    #endif

    private static func configured(_ target: FirebaseTarget, options: FirebaseOptions?) -> LiveBackend? {
        guard let handles = try? FirebaseSetup.configure(target, options: options) else { return nil }
        return LiveBackend(
            firebase: LiveFirebase(handles), auth: AccountAuth(handles),
            files: URL.applicationSupportDirectory.appending(path: "journal"))
    }

    func people() -> AsyncStream<Person?> {
        mapped(auth.changes()) { user in
            Optional.some(user.map { Person(uid: $0.uid, emailVerified: $0.emailVerified) })
        }
    }

    func signIn(email: String, password: String) async -> SignInFailure? {
        do {
            _ = try await auth.signIn(email: email, password: password)
            return nil
        } catch { return SignInFailure(error) }
    }

    func createAccount(email: String, password: String) async -> SignInFailure? {
        do {
            _ = try await auth.createAccount(email: email, password: password)
            return nil
        } catch { return SignInFailure(error) }
    }

    func signInWithApple(idToken: String, rawNonce: String, fullName: PersonNameComponents?) async -> SignInFailure? {
        do {
            _ = try await auth.signInWithApple(idToken: idToken, rawNonce: rawNonce, fullName: fullName)
            return nil
        } catch { return SignInFailure(error) }
    }

    func keyStates(uid: String, newJournalConfirmed: Bool) -> AsyncStream<KeyState> {
        resolver.watch(uid: uid, newJournalConfirmed: newJournalConfirmed)
    }

    func unlock(uid: String, record: KeyRecord, recoveryKey: RecoveryKey) throws -> StoredKey? {
        try resolver.unlock(uid: uid, record: record, recoveryKey: recoveryKey)
    }

    func startNewJournal(uid: String, replacing record: KeyRecord) async throws -> StoredKey {
        try await resolver.startNewJournal(uid: uid, replacing: record)
    }

    func open(uid: String, key: StoredKey) throws -> any JournalSource {
        let sealer = key.journalKey.sealer
        let store = try FirestoreStore(
            handles: handles, uid: uid, sealer: sealer, outboxDirectory: files.appending(path: "outbox"),
            deviceFiles: deviceFiles(uid))
        // Refusals of writes that settled while the app was not running surface only through this.
        Task { await store.reconcile() }
        return LiveSource(
            store: store, sealer: sealer, journalKey: key.journalKey, firestore: handles.firestore,
            directory: FirestoreKeyDirectory(handles.firestore),
            recoveryKeyText: key.recoveryKey.map { RecoveryKeyText.format($0.bytes) },
            deviceFiles: deviceFiles(uid))
    }

    private func deviceFiles(_ uid: String) -> URL { DeviceFileName.directory(in: files, uid: uid) }

    func sendVerificationEmail() async -> Bool { (try? await auth.sendVerificationEmail()) != nil }

    func reloadPerson() async -> Person? {
        (try? await auth.reload()).map { Person(uid: $0.uid, emailVerified: $0.emailVerified) }
    }

    func signOut(_ source: (any JournalSource)?, discardUnsynced: Bool) async -> SignOutFailure? {
        if let live = source as? LiveSource {
            do {
                try await live.store.signOut(
                    deviceFiles: deviceFiles(live.uid),
                    discardUnsynced: discardUnsynced)
            } catch {
                switch error {
                case .unsynced(let count): return .unsynced(count)
                }
            }
        }
        // The store's sign-out terminated Firestore; the next sign-in in this process needs a live instance.
        firebase.reopen()
        do { try auth.signOut() } catch { return .failed }
        return nil
    }
}

/// The Firebase handles in use. Sign-out and the erase terminate Firestore, after which only `clearPersistence`
/// may be called on it, so each of them ends by swapping in a fresh instance.
final class LiveFirebase: @unchecked Sendable {
    private let lock = NSLock()
    private var current: FirebaseHandles

    init(_ handles: FirebaseHandles) { current = handles }

    var handles: FirebaseHandles { lock.withLock { current } }

    func reopen() { lock.withLock { current = current.reopened() } }
}

struct LiveSource: JournalSource {
    let store: FirestoreStore
    let sealer: Sealer
    /// For backups, whose file carries the key wrapped, and for opening the household's key.
    let journalKey: JournalKey
    let firestore: Firestore
    let directory: FirestoreKeyDirectory
    let recoveryKeyText: String?
    let deviceFiles: URL?
    let refusals = RefusalLedger()

    var uid: String { store.uid }
    var journal: any Journal { FirestoreJournal(store, journalKey: journalKey) }

    func habits() -> AsyncStream<Snapshot<Habit>> { Self.snapshots(store.habits()) }

    func entries(from: Date, to: Date) -> AsyncStream<Snapshot<Entry>> { Self.snapshots(store.entries(from: from, to: to)) }

    func records(_ collection: StoreCollection, from: Date) -> AsyncStream<Snapshot<SealedRecord>> {
        Self.snapshots(store.records(collection, from: from))
    }

    func habitEntries(habitID: String, through: Store.Timestamp?, limit: Int) async -> Snapshot<Entry> {
        switch await store.habitEntries(habitID: habitID, through: through, limit: limit) {
        case .rows(let rows, let fromCache): Self.snapshot(rows, fromCache: fromCache)
        // Nothing confirmed, never an empty history.
        case .failed(let code): Snapshot(rows: [], fromCache: true, fault: code)
        }
    }

    func lately(entriesFrom: Date, mealsFrom: Date) async -> Lately? {
        guard let (entries, meals) = await store.confirmed(entriesFrom: entriesFrom, mealsFrom: mealsFrom) else { return nil }
        return Lately(entries: entries, meals: meals)
    }

    func isGone(entry id: String) async -> Bool { await store.isGone(entry: id) }

    func dayNotes() -> AsyncStream<Snapshot<DayNote>> { Self.snapshots(store.dayNotes()) }

    func photo(_ doc: String) async throws -> PhotoRead { try await store.coachPhoto(doc) }

    func reopened() { store.reopened() }

    func household(sinceWeek: String) -> AsyncStream<HouseholdView>? {
        store.household(journalKey: journalKey, sinceWeek: sinceWeek)
    }

    func putHouseholdSummary(_ summary: HouseholdSummary, in opened: HouseholdOpened, exists: Bool) async -> Bool {
        do {
            try await store.putHouseholdSummary(summary, in: opened, exists: exists)
            return true
        } catch {
            return false
        }
    }

    func consentStore(over cache: DeviceConsentStore) -> (any ConsentStoring)? {
        LiveConsentStore(
            consent: AccountConsentStore(uid: uid, firestore: firestore, cache: cache),
            switches: FirestoreFrozenSwitches(firestore), uid: uid, sealer: sealer)
    }

    func refusedChanges() -> AsyncStream<[RefusedChange]> {
        let ledger = refusals
        return mapped(AsyncStream { continuation in
            let task = Task {
                for await state in await store.sync() { continuation.yield(state) }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }) { [store] state in
            guard case .refused(let list) = state else { return ledger.seen([]) }
            // The record and the closed days are derived again at the next open, so a refusal of their writes is
            // nothing to show.
            let derivedActions = [RecordKeeping.action, DayClosing.action]
            let derived = list.filter { derivedActions.contains($0.line.action) }
            if !derived.isEmpty { Task { for r in derived { await store.dismiss(r) } } }
            return ledger.seen(list.filter { !derivedActions.contains($0.line.action) })
        }
    }

    func dismiss(_ change: RefusedChange) async {
        guard let refusal = refusals.refusal(change.id) else { return }
        await store.dismiss(refusal)
    }

    func recoveryKey() -> AsyncStream<RecoveryKeyFacts> {
        let (uid, directory, text) = (uid, directory, recoveryKeyText)
        return AsyncStream { continuation in
            let task = Task {
                // Unanswered (offline) yields nothing rather than "not saved", which would raise the Need wrongly.
                while !Task.isCancelled {
                    do {
                        let record = try await directory.fetch(uid: uid)
                        continuation.yield(
                            RecoveryKeyFacts(savedAt: record?.saved == true ? record?.createdAt.date : nil, text: text))
                        break
                    } catch {}
                    try? await Task.sleep(for: .seconds(30))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func markRecoveryKeySaved() async -> Bool {
        guard var record = try? await directory.fetch(uid: uid) else { return false }
        if record.saved { return true }
        record.saved = true
        do {
            try await directory.replace(uid: uid, record, ifKeyID: record.keyID)
            return true
        } catch { return false }
    }

    static func snapshot<T: Sendable>(_ rows: [Row<T>], fromCache: Bool) -> Snapshot<T> {
        Snapshot(rows: rows.map(\.value), pending: Set(rows.filter(\.pending).map(\.id)), fromCache: fromCache)
    }

    /// A failed listen keeps the last rows, unconfirmed, and says why; the store listens again on its own.
    static func snapshots<T: Sendable>(_ states: AsyncStream<ReadState<T>>) -> AsyncStream<Snapshot<T>> {
        AsyncStream { continuation in
            let task = Task {
                var last = Snapshot<T>(rows: [], fromCache: true)
                for await state in states {
                    switch state {
                    case .rows(let rows, let fromCache):
                        last = snapshot(rows, fromCache: fromCache)
                        continuation.yield(last)
                    case .failed(let code):
                        var faulted = last
                        faulted.fromCache = true
                        faulted.fault = code
                        continuation.yield(faulted)
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

extension FirestoreJournal: CacheCoverage {
    var entriesSyncedThrough: Date? { store.syncedThrough.entries }

    func cachedEntries(from: Date, to: Date) async -> [Entry]? { await store.cachedEntries(from: from, to: to) }
}

/// The store's refusals by id, each stamped the first time this phone saw it.
final class RefusalLedger: @unchecked Sendable {
    private let lock = NSLock()
    private var known: [String: (refusal: Refusal, at: Date)] = [:]

    func seen(_ list: [Refusal]) -> [RefusedChange] {
        lock.withLock {
            let now = Date()
            var next: [String: (refusal: Refusal, at: Date)] = [:]
            for r in list {
                let id = "\(r.line.sequence)"
                next[id] = (r, known[id]?.at ?? now)
            }
            known = next
            return list.map { r in
                let id = "\(r.line.sequence)"
                return RefusedChange(
                    id: id, words: Catalogue.refusedWords(r) ?? "A change wasn't saved.", seenAt: next[id]!.at)
            }
        }
    }

    func refusal(_ id: String) -> Refusal? { lock.withLock { known[id]?.refusal } }
}

extension SignInFailure {
    init(_ failure: AuthFailure) {
        self =
            switch failure {
            case .wrongPassword: .wrongPassword
            case .noAccount: .noAccount
            case .emailInUse: .emailInUse
            case .weakPassword: .weakPassword
            case .badEmail: .badEmail
            case .offline: .offline
            case .tooManyTries: .tooManyTries
            case .keychain: .keychain
            case .other: .other
            }
    }
}
