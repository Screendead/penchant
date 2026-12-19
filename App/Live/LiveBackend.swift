import Actions
import ActionsFirebase
@preconcurrency import FirebaseCore
import Foundation
import Store
import StoreFirebase

/// The Firebase backend. M1 builds reach only the local emulators under `demo-tracker`: no production options are
/// compiled in, and `FirebaseSetup` refuses an emulator target on any project that is not `demo-`.
struct LiveBackend: Backend {
    let handles: FirebaseHandles
    let auth: AccountAuth
    let resolver: KeyResolver
    let files: URL

    static func emulators(host: String = "127.0.0.1") -> LiveBackend? {
        let options = FirebaseOptions(googleAppID: "1:123456789012:ios:0123456789abcdef", gcmSenderID: "123456789012")
        options.projectID = "demo-tracker"
        options.apiKey = "demo-api-key-for-emulators-only-0000000"
        guard
            let handles = try? FirebaseSetup.configure(
                .emulators(host: host, firestorePort: 8080, authPort: 9099), options: options)
        else { return nil }
        return LiveBackend(
            handles: handles, auth: AccountAuth(handles),
            resolver: KeyResolver(store: KeychainJournalKeyStore(), directory: FirestoreKeyDirectory(handles.firestore)),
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
            handles: handles, uid: uid, sealer: sealer, outboxDirectory: files.appending(path: "outbox"))
        return LiveSource(store: store, sealer: sealer)
    }

    func sendVerificationEmail() async -> Bool { (try? await auth.sendVerificationEmail()) != nil }

    func reloadPerson() async -> Person? {
        (try? await auth.reload()).map { Person(uid: $0.uid, emailVerified: $0.emailVerified) }
    }

    func signOut(_ source: (any JournalSource)?, discardUnsynced: Bool) async -> SignOutFailure? {
        if let live = source as? LiveSource {
            do {
                try await live.store.signOut(
                    deviceFiles: files.appending(path: "device").appending(path: live.uid),
                    discardUnsynced: discardUnsynced)
            } catch {
                switch error {
                case .unsynced(let count): return .unsynced(count)
                }
            }
        }
        do { try auth.signOut() } catch { return .failed }
        return nil
    }
}

struct LiveSource: JournalSource {
    let store: FirestoreStore
    let sealer: Sealer

    var uid: String { store.uid }
    var journal: any Journal { FirestoreJournal(store) }

    func habits() -> AsyncStream<Snapshot<Habit>> { mapped(store.habits()) { Self.snapshot($0) } }

    func entries(from: Date, to: Date) -> AsyncStream<Snapshot<Entry>> {
        mapped(store.entries(from: from, to: to)) { Self.snapshot($0) }
    }

    func records(_ collection: StoreCollection, from: Date) -> AsyncStream<Snapshot<SealedRecord>> {
        mapped(store.records(collection, from: from)) { Self.snapshot($0) }
    }

    /// A failed listen keeps the last rows on screen.
    static func snapshot<T: Sendable>(_ state: ReadState<T>) -> Snapshot<T>? {
        guard case .rows(let rows, let fromCache) = state else { return nil }
        return Snapshot(
            rows: rows.map(\.value), pending: Set(rows.filter(\.pending).map(\.id)), fromCache: fromCache)
    }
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
