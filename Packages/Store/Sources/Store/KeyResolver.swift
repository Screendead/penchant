import Foundation

/// The server's `keys/{uid}`, read from the server, never the cache.
public protocol KeyDirectory: Sendable {
    /// Nil when the account has no record. Throws `KeyDirectoryError.unavailable` offline or on a timeout.
    func fetch(uid: String) async throws -> KeyRecord?
    /// Creates `record` unless one exists, in a transaction, and returns whichever is kept, so two racing devices
    /// end with one key.
    func createIfAbsent(uid: String, _ record: KeyRecord) async throws -> KeyRecord
}

public enum KeyDirectoryError: Error, Equatable, Sendable {
    case unavailable
}

public enum KeyState: Equatable, Sendable {
    case ready(StoredKey)
    /// The server holds a key this device does not have: wait for iCloud Keychain, or the recovery key.
    case needsRecovery(KeyRecord, otherKeyHere: Bool)
    /// No record yet, and another sign-in's journal is on this device: say so before making an empty journal.
    case secondAccount(others: [String])
    /// The server could not be asked and no key is here: nothing can be created.
    case unknown
}

/// The contract's resolution order: keychain first; then the server's record; a matching id is ready, another is
/// recovery; no record makes keys, saved to the keychain before the server.
public struct KeyResolver: Sendable {
    public let store: any JournalKeyStore
    public let directory: any KeyDirectory
    public let now: @Sendable () -> Date

    public init(store: any JournalKeyStore, directory: any KeyDirectory, now: @escaping @Sendable () -> Date = Date.init) {
        self.store = store
        self.directory = directory
        self.now = now
    }

    /// One pass. `newJournalConfirmed` is the person's answer to the second-account warning.
    public func resolve(uid: String, newJournalConfirmed: Bool = false) async throws -> KeyState {
        let stored = try store.read(uid: uid)
        let record: KeyRecord?
        do {
            record = try await directory.fetch(uid: uid)
        } catch KeyDirectoryError.unavailable {
            return stored.map(KeyState.ready) ?? .unknown
        }
        if let record { return against(stored, record) }
        if stored == nil, !newJournalConfirmed {
            let others = try store.otherJournals(than: uid)
            if !others.isEmpty { return .secondAccount(others: others) }
        }
        var local = try stored ?? store.save(uid: uid, journalKey: .generate(), recoveryKey: .generate())
        if local.recoveryKey == nil {
            local = try store.save(uid: uid, journalKey: local.journalKey, recoveryKey: .generate())
        }
        let mine = KeyRecord(journalKey: local.journalKey, recoveryKey: local.recoveryKey!, uid: uid, now: now())
        do {
            return against(local, try await directory.createIfAbsent(uid: uid, mine))
        } catch KeyDirectoryError.unavailable {
            // As the Flutter app: a key made in this pass is not used until the server has its record; the next
            // pass finds it in the keychain and publishes it.
            return stored.map(KeyState.ready) ?? .unknown
        }
    }

    func against(_ stored: StoredKey?, _ record: KeyRecord) -> KeyState {
        if let stored, stored.journalKey.keyID == record.keyID { return .ready(stored) }
        return .needsRecovery(record, otherKeyHere: stored != nil)
    }

    /// The recovery key typed on the unlock page: opens the server's wrap and saves the journal key here.
    public func unlock(uid: String, record: KeyRecord, recoveryKey: RecoveryKey) throws -> StoredKey? {
        guard let key = try? JournalKey.unwrap(record.wrapped, recoveryKey: recoveryKey, uid: uid),
            key.keyID == record.keyID
        else { return nil }
        if let other = try store.read(uid: uid), other.journalKey != key { try store.delete(uid: uid) }
        return try store.save(uid: uid, journalKey: key, recoveryKey: recoveryKey)
    }
}
