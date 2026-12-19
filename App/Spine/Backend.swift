import Actions
import Foundation
import Store

/// Why a sign-in failed, for the sign-in pages to word.
enum SignInFailure: Error, Equatable, Sendable {
    case wrongPassword, noAccount, emailInUse, weakPassword, badEmail, offline, tooManyTries, keychain, other
}

enum SignOutFailure: Error, Equatable, Sendable {
    /// This many changes have not reached the server; sign out again with `discardUnsynced` to lose them.
    case unsynced(Int)
    case failed
}

struct Person: Equatable, Sendable {
    let uid: String
    let emailVerified: Bool
}

/// Rows as a listener last saw them; `pending` holds the ids written here and not yet on the server.
struct Snapshot<T: Sendable>: Sendable {
    var rows: [T]
    var pending: Set<String> = []
    /// True while the rows come only from this phone's cache and the server has not confirmed them.
    var fromCache = false
}

/// One signed-in person's journal: the reads screens show and the `Journal` actions write through.
protocol JournalSource: Sendable {
    var uid: String { get }
    var journal: any Journal { get }
    var sealer: Sealer { get }
    /// Every habit, archived included, oldest first.
    func habits() -> AsyncStream<Snapshot<Habit>>
    /// Entries with `from <= createdAt < to`, oldest first.
    func entries(from: Date, to: Date) -> AsyncStream<Snapshot<Entry>>
    /// A born-sealed collection's records with `createdAt >= from`, oldest first.
    func records(_ collection: StoreCollection, from: Date) -> AsyncStream<Snapshot<SealedRecord>>
}

/// Sign-in, keys and the store behind `AppModel`. `App/Live` holds the Firebase one, `App/Preview` the in-memory one;
/// nothing else in `App/` imports Firebase.
protocol Backend: Sendable {
    func people() -> AsyncStream<Person?>
    func signIn(email: String, password: String) async -> SignInFailure?
    func createAccount(email: String, password: String) async -> SignInFailure?
    func signInWithApple(idToken: String, rawNonce: String, fullName: PersonNameComponents?) async -> SignInFailure?
    func keyStates(uid: String, newJournalConfirmed: Bool) -> AsyncStream<KeyState>
    /// Nil when the recovery key does not open this journal.
    func unlock(uid: String, record: KeyRecord, recoveryKey: RecoveryKey) throws -> StoredKey?
    func startNewJournal(uid: String, replacing record: KeyRecord) async throws -> StoredKey
    func open(uid: String, key: StoredKey) throws -> any JournalSource
    func signOut(_ source: (any JournalSource)?, discardUnsynced: Bool) async -> SignOutFailure?
    /// "Send the link again". False when it could not be sent.
    func sendVerificationEmail() async -> Bool
    /// The signed-in person as the server has them now; nil when it could not be asked.
    func reloadPerson() async -> Person?
}

func mapped<T: Sendable, U: Sendable>(_ stream: AsyncStream<T>, _ transform: @escaping @Sendable (T) -> U?) -> AsyncStream<U> {
    AsyncStream { continuation in
        let task = Task {
            for await value in stream {
                if let out = transform(value) { continuation.yield(out) }
            }
            continuation.finish()
        }
        continuation.onTermination = { _ in task.cancel() }
    }
}
