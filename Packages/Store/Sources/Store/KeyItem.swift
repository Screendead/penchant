import Foundation
import Security

/// The journal key as it sits on this device: the Flutter app's keychain item, read and written in the same layout
/// so either app finds it with nothing typed. Generic password, service `flutter_secure_storage_service`, account
/// `penchant.journal-key.{uid}`, value `{"v":1,"key":<base64>,"recovery":<base64 or null>}`; synchronizable and
/// after-first-unlock, or this-device-only where iCloud Keychain refused it.
public struct StoredKey: Equatable, Sendable {
    public enum Location: Sendable { case synced, thisDevice }

    public let journalKey: JournalKey
    public let recoveryKey: RecoveryKey?
    public let location: Location

    public init(journalKey: JournalKey, recoveryKey: RecoveryKey?, location: Location) {
        self.journalKey = journalKey
        self.recoveryKey = recoveryKey
        self.location = location
    }
}

public enum KeyItem {
    public static let service = "flutter_secure_storage_service"
    static let accountPrefix = "penchant.journal-key."
    static let formatVersion: Int64 = 1

    public static func account(uid: String) -> String { accountPrefix + uid }

    /// The uid an item's account names, or nil for any other item of the service.
    public static func uid(ofAccount account: String) -> String? {
        account.hasPrefix(accountPrefix) ? String(account.dropFirst(accountPrefix.count)) : nil
    }

    public static func encode(journalKey: JournalKey, recoveryKey: RecoveryKey?) -> Data {
        JSON.encode(
            JSONObject([
                "v": .int(formatVersion),
                "key": .string(journalKey.bytes.base64EncodedString()),
                "recovery": recoveryKey.map { .string($0.bytes.base64EncodedString()) } ?? .null,
            ]))
    }

    /// Nil where the Flutter app throws "Unreadable journal key item": not an object, another version, no key.
    public static func decode(_ value: Data, location: StoredKey.Location) -> StoredKey? {
        guard let o = (try? JSON.decode(value))?.object, o["v"] == .int(formatVersion),
            let k = o["key"]?.string, let kb = Data(base64Encoded: k), let key = try? JournalKey(kb)
        else { return nil }
        let recovery = o["recovery"]?.string.flatMap { Data(base64Encoded: $0) }.flatMap { try? RecoveryKey($0) }
        return StoredKey(journalKey: key, recoveryKey: recovery, location: location)
    }
}

public enum KeyStoreError: Error, Equatable, Sendable {
    /// A different journal key is already stored for this uid; it is never overwritten.
    case conflict
    case keychain(Int32)
    case unreadable
}

/// Where this device keeps journal keys. The keychain in the app; an in-memory fake in tests.
public protocol JournalKeyStore: Sendable {
    func read(uid: String) throws(KeyStoreError) -> StoredKey?
    /// Saves `journalKey` (and the recovery key, or the one already kept). Refuses a different key over a stored one.
    @discardableResult
    func save(uid: String, journalKey: JournalKey, recoveryKey: RecoveryKey?) throws(KeyStoreError) -> StoredKey
    func delete(uid: String) throws(KeyStoreError)
    /// Uids with a journal key item here: the second-empty-account warning looks for any other than the signed-in one.
    func uidsWithKeys() throws(KeyStoreError) -> [String]
}

extension JournalKeyStore {
    /// The other sign-ins whose journal sits on this device, checked before a new key is made for `uid`.
    public func otherJournals(than uid: String) throws(KeyStoreError) -> [String] {
        try uidsWithKeys().filter { $0 != uid }
    }

    /// The save rule both stores share: the same key may be saved again (adding a recovery key); a different one may not.
    func merged(_ existing: StoredKey?, _ journalKey: JournalKey, _ recoveryKey: RecoveryKey?) throws(KeyStoreError)
        -> RecoveryKey?
    {
        if let existing, existing.journalKey != journalKey { throw .conflict }
        return recoveryKey ?? existing?.recoveryKey
    }
}

/// The real store: the Flutter app's item in the app's default access group.
public struct KeychainJournalKeyStore: JournalKeyStore {
    public init() {}

    func base(_ uid: String?) -> [String: Any] {
        var q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: KeyItem.service]
        if let uid { q[kSecAttrAccount as String] = KeyItem.account(uid: uid) }
        #if os(macOS)
            q[kSecUseDataProtectionKeychain as String] = true
        #endif
        return q
    }

    public func read(uid: String) throws(KeyStoreError) -> StoredKey? {
        var q = base(uid)
        // One query finds the synced item or the this-device fallback.
        q[kSecAttrSynchronizable as String] = kSecAttrSynchronizableAny
        q[kSecReturnData as String] = true
        q[kSecReturnAttributes as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitAll
        var out: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &out)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let items = out as? [[String: Any]] else { throw .keychain(status) }
        // The synced item wins, as the Flutter app reads it first.
        let isSynced = { (i: [String: Any]) in (i[kSecAttrSynchronizable as String] as? Bool) == true }
        let ordered = items.filter(isSynced) + items.filter { !isSynced($0) }
        for item in ordered {
            guard let data = item[kSecValueData as String] as? Data else { continue }
            let synced = (item[kSecAttrSynchronizable as String] as? Bool) == true
            if let key = KeyItem.decode(data, location: synced ? .synced : .thisDevice) { return key }
        }
        throw .unreadable
    }

    @discardableResult
    public func save(uid: String, journalKey: JournalKey, recoveryKey: RecoveryKey?) throws(KeyStoreError) -> StoredKey {
        let existing = try read(uid: uid)
        let recovery = try merged(existing, journalKey, recoveryKey)
        let value = KeyItem.encode(journalKey: journalKey, recoveryKey: recovery)
        if existing?.location != .thisDevice {
            var q = base(uid)
            q[kSecAttrSynchronizable as String] = kCFBooleanTrue
            let status = upsert(q, value, accessible: kSecAttrAccessibleAfterFirstUnlock)
            if status == errSecSuccess {
                return StoredKey(journalKey: journalKey, recoveryKey: recovery, location: .synced)
            }
        }
        var q = base(uid)
        q[kSecAttrSynchronizable as String] = kCFBooleanFalse
        let status = upsert(q, value, accessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly)
        guard status == errSecSuccess else { throw .keychain(status) }
        return StoredKey(journalKey: journalKey, recoveryKey: recovery, location: .thisDevice)
    }

    func upsert(_ query: [String: Any], _ value: Data, accessible: CFString) -> OSStatus {
        let update: [String: Any] = [kSecValueData as String: value, kSecAttrAccessible as String: accessible]
        let status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
        guard status == errSecItemNotFound else { return status }
        return SecItemAdd(query.merging(update) { $1 } as CFDictionary, nil)
    }

    public func delete(uid: String) throws(KeyStoreError) {
        var q = base(uid)
        q[kSecAttrSynchronizable as String] = kSecAttrSynchronizableAny
        let status = SecItemDelete(q as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw .keychain(status) }
    }

    public func uidsWithKeys() throws(KeyStoreError) -> [String] {
        var q = base(nil)
        q[kSecAttrSynchronizable as String] = kSecAttrSynchronizableAny
        q[kSecReturnAttributes as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitAll
        var out: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &out)
        if status == errSecItemNotFound { return [] }
        guard status == errSecSuccess, let items = out as? [[String: Any]] else { throw .keychain(status) }
        return Array(Set(items.compactMap { ($0[kSecAttrAccount as String] as? String).flatMap(KeyItem.uid(ofAccount:)) }))
            .sorted()
    }
}

/// A journal key store in memory, for tests and previews.
public final class MemoryJournalKeyStore: JournalKeyStore, @unchecked Sendable {
    private let lock = NSLock()
    private var items: [String: Data] = [:]
    public init() {}

    /// An item as another app wrote it, raw.
    public func put(uid: String, value: Data) { lock.withLock { items[uid] = value } }

    public func read(uid: String) throws(KeyStoreError) -> StoredKey? {
        guard let data = lock.withLock({ items[uid] }) else { return nil }
        guard let key = KeyItem.decode(data, location: .synced) else { throw .unreadable }
        return key
    }

    @discardableResult
    public func save(uid: String, journalKey: JournalKey, recoveryKey: RecoveryKey?) throws(KeyStoreError) -> StoredKey {
        let recovery = try merged(try read(uid: uid), journalKey, recoveryKey)
        put(uid: uid, value: KeyItem.encode(journalKey: journalKey, recoveryKey: recovery))
        return StoredKey(journalKey: journalKey, recoveryKey: recovery, location: .synced)
    }

    public func delete(uid: String) throws(KeyStoreError) { _ = lock.withLock { items.removeValue(forKey: uid) } }
    public func uidsWithKeys() throws(KeyStoreError) -> [String] { lock.withLock { items.keys.sorted() } }
}
