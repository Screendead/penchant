import Foundation

/// The server's `keys/{uid}`, read from the server, never the cache.
public protocol KeyDirectory: Sendable {
    /// Nil when the account has no record. Throws `KeyDirectoryError.unavailable` offline or on a timeout.
    func fetch(uid: String) async throws -> KeyRecord?
    /// Creates `record` unless one exists, in a transaction, and returns whichever is kept, so two racing devices
    /// end with one key.
    func createIfAbsent(uid: String, _ record: KeyRecord) async throws -> KeyRecord
    /// Puts `record` in place of the record whose key id is `keyID`, in a transaction. Throws
    /// `KeyDirectoryError.changed` when the server holds another record (or none) by then.
    func replace(uid: String, _ record: KeyRecord, ifKeyID keyID: String) async throws
}

public enum KeyDirectoryError: Error, Equatable, Sendable {
    case unavailable
    /// The record is no longer the one the person was shown.
    case changed
}

/// The id of a journal key this phone made that no server record is known to name yet. Not a secret: the record holds
/// the id in the clear.
public protocol UnpublishedKeys: Sendable {
    func keyID(uid: String) -> String?
    /// Nil once the server has the key's record.
    func set(_ keyID: String?, uid: String)
}

public struct DefaultsUnpublishedKeys: UnpublishedKeys, @unchecked Sendable {
    let defaults: UserDefaults
    public init(_ defaults: UserDefaults = .standard) { self.defaults = defaults }
    private func name(_ uid: String) -> String { "journalKeyUnpublished.\(uid)" }
    public func keyID(uid: String) -> String? { defaults.string(forKey: name(uid)) }
    public func set(_ keyID: String?, uid: String) { defaults.set(keyID, forKey: name(uid)) }
}

/// For tests.
public final class MemoryUnpublishedKeys: UnpublishedKeys, @unchecked Sendable {
    private let lock = NSLock()
    private var ids: [String: String] = [:]
    public init() {}
    public func keyID(uid: String) -> String? { lock.withLock { ids[uid] } }
    public func set(_ keyID: String?, uid: String) { lock.withLock { ids[uid] = keyID } }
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
/// recovery; no record makes keys, saved to the keychain before the server. A key made here opens nothing until the
/// server has its record: until then another phone's key may still become the journal's.
public struct KeyResolver: Sendable {
    public let store: any JournalKeyStore
    public let directory: any KeyDirectory
    public let unpublished: any UnpublishedKeys
    public let now: @Sendable () -> Date

    public init(
        store: any JournalKeyStore, directory: any KeyDirectory, unpublished: any UnpublishedKeys,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.store = store
        self.directory = directory
        self.unpublished = unpublished
        self.now = now
    }

    /// One pass. `newJournalConfirmed` is the person's answer to the second-account warning.
    public func resolve(uid: String, newJournalConfirmed: Bool = false) async throws -> KeyState {
        let stored = try store.read(uid: uid)
        let unanswered = usable(stored, uid: uid).map(KeyState.ready) ?? .unknown
        let record: KeyRecord?
        do {
            record = try await directory.fetch(uid: uid)
        } catch KeyDirectoryError.unavailable {
            return unanswered
        }
        if let record { return answered(stored, record, uid: uid) }
        if stored == nil, !newJournalConfirmed {
            let others = try store.otherJournals(than: uid)
            if !others.isEmpty { return .secondAccount(others: others) }
        }
        var local: StoredKey
        if let stored {
            local = stored
        } else {
            let made = JournalKey.generate()
            // Marked before it is saved, so a kill between the two never leaves a key that looks published.
            unpublished.set(made.keyID, uid: uid)
            local = try store.save(uid: uid, journalKey: made, recoveryKey: .generate())
        }
        if local.recoveryKey == nil {
            local = try store.save(uid: uid, journalKey: local.journalKey, recoveryKey: .generate())
        }
        let mine = KeyRecord(journalKey: local.journalKey, recoveryKey: local.recoveryKey!, uid: uid, now: now())
        do {
            return answered(local, try await directory.createIfAbsent(uid: uid, mine), uid: uid)
        } catch KeyDirectoryError.unavailable {
            // The next pass finds the key in the keychain and publishes it.
            return unanswered
        }
    }

    /// The key here, unless this phone made it and the server has never been seen to have it.
    func usable(_ stored: StoredKey?, uid: String) -> StoredKey? {
        stored.flatMap { unpublished.keyID(uid: uid) == $0.journalKey.keyID ? nil : $0 }
    }

    /// The server's record against the key here.
    func answered(_ stored: StoredKey?, _ record: KeyRecord, uid: String) -> KeyState {
        let state = against(stored, record)
        if case .ready = state { unpublished.set(nil, uid: uid) }
        return state
    }

    /// Every 5 seconds and on each `resumes` event (iOS suspends timers in the background), for as long as it is
    /// iterated. A tick that comes while the last recheck runs is dropped, not queued behind it.
    public static func rechecks(every: Duration = .seconds(5), resumes: AsyncStream<Void>? = nil) -> AsyncStream<Void> {
        let (stream, continuation) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(0))
        let timer = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: every)
                continuation.yield()
            }
        }
        let resumed = Task {
            guard let resumes else { return }
            for await _ in resumes { continuation.yield() }
        }
        continuation.onTermination = { _ in
            timer.cancel()
            resumed.cancel()
        }
        return stream
    }

    /// The key state now and as it changes: the keychain's key first, so sealing never waits on the network, then
    /// the server's answer. No answer never takes back a `ready`; a record that names another key does, and the reader
    /// must then close what it opened. After `unknown` each recheck reads the keychain and asks the server again; after
    /// `needsRecovery` each recheck reads the keychain alone, until iCloud Keychain delivers the key the record
    /// names. Ends at `ready` or `secondAccount`; cancelling the iteration stops the rechecks.
    public func watch(
        uid: String, newJournalConfirmed: Bool = false,
        rechecks: @escaping @Sendable () -> AsyncStream<Void> = { KeyResolver.rechecks() }
    ) -> AsyncStream<KeyState> {
        let (stream, continuation) = AsyncStream<KeyState>.makeStream()
        let task = Task {
            var last: KeyState?
            func publish(_ s: KeyState) {
                if s == .unknown, case .ready = last { return }
                if s != last { continuation.yield(s) }
                last = s
            }
            if let here = usable(try? store.read(uid: uid), uid: uid) { publish(.ready(here)) }
            var state = (try? await resolve(uid: uid, newJournalConfirmed: newJournalConfirmed)) ?? .unknown
            publish(state)
            if case .unknown = state {
                for await _ in rechecks() {
                    guard let next = try? await resolve(uid: uid, newJournalConfirmed: newJournalConfirmed),
                        next != .unknown
                    else { continue }
                    state = next
                    publish(next)
                    break
                }
            }
            if case .needsRecovery(let record, _) = state {
                for await _ in rechecks() {
                    if let here = try? store.read(uid: uid), here.journalKey.keyID == record.keyID {
                        publish(.ready(here))
                        break
                    }
                }
            }
            continuation.finish()
        }
        continuation.onTermination = { _ in task.cancel() }
        return stream
    }

    /// "Start a new journal", reached only from the unlock page: `locked` is the record `needsRecovery` named. Makes
    /// a new journal key and recovery key and puts their record in place of `locked` only if the server still holds it;
    /// only then does the new key take the place of any key here, so a refusal or a lost connection leaves this phone's
    /// key where it was. It never touches the documents sealed under the old key (they
    /// stay on the server, unreadable), another sign-in's keychain item, the outbox or any backup file.
    public func startNewJournal(uid: String, replacing locked: KeyRecord) async throws -> StoredKey {
        let (journalKey, recoveryKey) = (JournalKey.generate(), RecoveryKey.generate())
        let record = KeyRecord(journalKey: journalKey, recoveryKey: recoveryKey, uid: uid, now: now())
        let before = try store.read(uid: uid)
        try await directory.replace(uid: uid, record, ifKeyID: locked.keyID)
        try store.delete(uid: uid)
        do {
            let stored = try store.save(uid: uid, journalKey: journalKey, recoveryKey: recoveryKey)
            unpublished.set(nil, uid: uid)
            return stored
        } catch {
            if let before { try? store.save(uid: uid, journalKey: before.journalKey, recoveryKey: before.recoveryKey) }
            throw error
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
