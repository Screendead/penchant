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
    /// The server refused the read with this error code; `rows` are the last ones heard and the store is retrying.
    var fault: Int? = nil
}

/// A change the server refused, worded for the refused-changes page.
struct RefusedChange: Identifiable, Equatable, Sendable {
    let id: String
    let words: String
    /// When this phone first learned of it; the store keeps no time on a refusal.
    let seenAt: Date
}

/// The journal key's server record as the Needs read it.
struct RecoveryKeyFacts: Equatable, Sendable {
    /// Nil until the record says saved. The record keeps a flag, not a time, so a save made on an earlier launch
    /// reads as the key's creation time.
    var savedAt: Date?
    /// The recovery key in its typed form; nil when this phone does not hold it (the key came through iCloud).
    var text: String?
}

/// What the Needs read about the account beyond the journal: refused writes and the recovery key.
protocol AccountSource: Sendable {
    func refusedChanges() -> AsyncStream<[RefusedChange]>
    /// "Dismiss" on a refused change.
    func dismiss(_ change: RefusedChange) async
    func recoveryKey() -> AsyncStream<RecoveryKeyFacts>
    /// Marks the server's key record saved, after the type-back check. False when the server could not be reached.
    func markRecoveryKeySaved() async -> Bool
}

/// A backup file made from the server's copy and opened again with this phone's key before it is offered.
struct BackupDraft: Equatable, Sendable {
    let file: Data
    let createdAt: Date
    /// "Penchant backup 2026-12-19.penchant"
    let fileName: String
    /// How many documents each collection holds, for the page that says what is in it.
    let counts: [BackupCount]
}

struct BackupCount: Equatable, Sendable, Identifiable {
    let collection: String
    let documents: Int
    var id: String { collection }
}

enum BackupProblem: Error, Equatable, Sendable {
    case offline
    /// This many changes have not reached the server yet.
    case unsynced(Int)
    case noRecoveryKey
    case failed
}

enum RestoreEvent: Equatable, Sendable {
    case progress(done: Int, total: Int)
    /// Documents restored, and how many were skipped for each reason, in words.
    case finished(restored: Int, skipped: [String: Int])
    case failed(BackupProblem)
}

/// Backup and restore in format 2 (`data-sync-and-sealing.md` section 10). Restore never adopts the backup's key.
protocol BackupSource: Sendable {
    func make() async -> Result<BackupDraft, BackupProblem>
    /// Restore needs an empty account. Nil when the server could not be asked.
    func accountIsEmpty() async -> Bool?
    /// Reseals each document of `backup` under this account's key; resumes after a quit.
    func restore(_ backup: OpenedBackup) -> AsyncStream<RestoreEvent>
}

/// One signed-in person's journal: the reads screens show and the `Journal` actions write through.
protocol JournalSource: AccountSource {
    var uid: String { get }
    var journal: any Journal { get }
    var sealer: Sealer { get }
    /// Every habit, archived included, oldest first.
    func habits() -> AsyncStream<Snapshot<Habit>>
    /// Entries with `from <= createdAt < to`, oldest first.
    func entries(from: Date, to: Date) -> AsyncStream<Snapshot<Entry>>
    /// A born-sealed collection's records with `createdAt >= from`, oldest first.
    func records(_ collection: StoreCollection, from: Date) -> AsyncStream<Snapshot<SealedRecord>>
    /// One page of a habit's entries, newest first, at or before `through` (nil: from the newest), read once. The
    /// next page asks `through` the last row's `createdAt`; the caller drops ids it already holds.
    func habitEntries(habitID: String, through: Timestamp?, limit: Int) async -> Snapshot<Entry>
    /// Every day note, listened whole.
    func dayNotes() -> AsyncStream<Snapshot<DayNote>>
    /// Where this journal's sealed device files live; sign-out deletes it. Nil keeps them in memory.
    var deviceFiles: URL? { get }
    /// Nil where backups cannot be made.
    var backups: (any BackupSource)? { get }
    /// The consent kept where the server reads it, with `cache` as this phone's copy. Nil keeps it on this phone.
    func consentStore(over cache: DeviceConsentStore) -> (any ConsentStoring)?
    /// The household this account is in, its plans read from `sinceWeek`'s Monday. Nil where households are not read.
    func household(sinceWeek: String) -> AsyncStream<HouseholdView>?
    /// False when the write was refused.
    func putHouseholdSummary(_ summary: HouseholdSummary, in opened: HouseholdOpened, exists: Bool) async -> Bool
    /// The kitchen, plans, children and what hangs off them as last heard: the household's while the person is in
    /// one that opens, else their own. Nil where they are not read.
    func foodShelves() -> AsyncStream<FoodShelvesView>?
    /// Start, pair, join and leave. Nil where households cannot be changed.
    var householdDoor: (any HouseholdDoor)? { get }
    /// Export my data. Nil where the server's copy cannot be read.
    var exports: (any ExportSource)? { get }
}

extension JournalSource {
    func dayNotes() -> AsyncStream<Snapshot<DayNote>> { AsyncStream { $0.finish() } }
    var deviceFiles: URL? { nil }
    var backups: (any BackupSource)? { nil }
    func consentStore(over cache: DeviceConsentStore) -> (any ConsentStoring)? { nil }
    func household(sinceWeek: String) -> AsyncStream<HouseholdView>? { nil }
    func putHouseholdSummary(_ summary: HouseholdSummary, in opened: HouseholdOpened, exists: Bool) async -> Bool { false }
    func foodShelves() -> AsyncStream<FoodShelvesView>? { nil }
    var householdDoor: (any HouseholdDoor)? { nil }
    var exports: (any ExportSource)? { nil }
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
    /// The account page and delete account. Nil where the account cannot be changed.
    var account: (any AccountBackend)? { get }
}

extension Backend {
    var account: (any AccountBackend)? { nil }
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
