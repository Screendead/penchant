import Foundation
import Testing

@testable import Store

// A key this phone made is used only once the server has its record, and the key here is replaced only once the server
// has taken the new one. Each is tried with the server answering before and after.

/// Refuses to save while `full`, as a keychain can.
private final class FullKeyStore: JournalKeyStore, @unchecked Sendable {
    let inner = MemoryJournalKeyStore()
    var refuses: JournalKey?
    func read(uid: String) throws(KeyStoreError) -> StoredKey? { try inner.read(uid: uid) }
    func save(uid: String, journalKey: JournalKey, recoveryKey: RecoveryKey?) throws(KeyStoreError) -> StoredKey {
        if let refuses, journalKey != refuses { throw .keychain(-1) }
        return try inner.save(uid: uid, journalKey: journalKey, recoveryKey: recoveryKey)
    }
    func delete(uid: String) throws(KeyStoreError) { try inner.delete(uid: uid) }
    func uidsWithKeys() throws(KeyStoreError) -> [String] { try inner.uidsWithKeys() }
}

/// Answers `fetch` with "no record", then goes offline before the record can be made.
private final class LosesTheConnection: KeyDirectory, @unchecked Sendable {
    func fetch(uid: String) async throws -> KeyRecord? { nil }
    func createIfAbsent(uid: String, _ record: KeyRecord) async throws -> KeyRecord { throw KeyDirectoryError.unavailable }
    func replace(uid: String, _ record: KeyRecord, ifKeyID keyID: String) async throws { throw KeyDirectoryError.unavailable }
}

@Suite struct AKeyTheServerHasNotTaken {
    let store = MemoryJournalKeyStore()
    let marks = MemoryUnpublishedKeys()

    /// The first launch: the key is made and saved, and its record never arrives.
    func makeOffline() async throws -> StoredKey {
        let first = try await KeyResolver(store: store, directory: LosesTheConnection(), unpublished: marks).resolve(uid: "u")
        #expect(first == .unknown)
        return try #require(try store.read(uid: "u"))
    }

    @Test func itOpensNothingAtTheNextLaunchOffline() async throws {
        _ = try await makeOffline()
        let offline = MemoryDirectory()
        offline.offline = true
        let resolver = KeyResolver(store: store, directory: offline, unpublished: marks)
        #expect(try await resolver.resolve(uid: "u") == .unknown)
        #expect(await states(resolver.watch(uid: "u", rechecks: Ticks().source), count: 1) == [.unknown])
    }

    @Test func itIsPublishedAndUsedOnceTheServerAnswers() async throws {
        let made = try await makeOffline()
        let directory = MemoryDirectory()
        let resolver = KeyResolver(store: store, directory: directory, unpublished: marks)
        #expect(await states(resolver.watch(uid: "u", rechecks: Ticks().source), count: 9) == [.ready(made)])
        #expect(directory.records["u"]?.keyID == made.journalKey.keyID)
        // From then on it opens the journal with no connection, as any other.
        directory.offline = true
        #expect(try await resolver.resolve(uid: "u") == .ready(made))
    }

    @Test func anotherPhonesKeyWinsAndThisOneWasNeverReady() async throws {
        _ = try await makeOffline()
        let directory = MemoryDirectory()
        directory.records["u"] = KeyRecord(journalKey: .generate(), recoveryKey: .generate(), uid: "u", now: Date())
        let got = await states(
            KeyResolver(store: store, directory: directory, unpublished: marks).watch(uid: "u", rechecks: Ticks().source), count: 1)
        #expect(got == [.needsRecovery(try #require(directory.records["u"]), otherKeyHere: true)])
    }

    /// Every phone that has the app today: a key and no mark. It must open with no connection exactly as before.
    @Test func aKeyFromBeforeTheMarkOpensOffline() async throws {
        let key = try store.save(uid: "u", journalKey: .generate(), recoveryKey: .generate())
        let offline = MemoryDirectory()
        offline.offline = true
        let resolver = KeyResolver(store: store, directory: offline, unpublished: marks)
        #expect(await states(resolver.watch(uid: "u", rechecks: Ticks().source), count: 9) == [.ready(key)])
    }

    @Test func aRecordNamingAnotherKeyFollowsReady() async throws {
        let key = try store.save(uid: "u", journalKey: .generate(), recoveryKey: .generate())
        let directory = MemoryDirectory()
        directory.records["u"] = KeyRecord(journalKey: .generate(), recoveryKey: .generate(), uid: "u", now: Date())
        let got = await states(
            KeyResolver(store: store, directory: directory, unpublished: marks).watch(uid: "u", rechecks: Ticks().source), count: 2)
        #expect(got == [.ready(key), .needsRecovery(try #require(directory.records["u"]), otherKeyHere: true)])
    }
}

@Suite struct TheKeyHereOutlivesARefusal {
    @Test func offlineAndRefusedLeaveTheKeyHere() async throws {
        let store = MemoryJournalKeyStore()
        let mine = try store.save(uid: "u", journalKey: .generate(), recoveryKey: .generate())
        let directory = MemoryDirectory()
        let locked = KeyRecord(journalKey: .generate(), recoveryKey: .generate(), uid: "u", now: Date())
        directory.records["u"] = locked
        let resolver = KeyResolver(store: store, directory: directory, unpublished: MemoryUnpublishedKeys())

        directory.offline = true
        await #expect(throws: KeyDirectoryError.unavailable) { try await resolver.startNewJournal(uid: "u", replacing: locked) }
        #expect(try store.read(uid: "u") == mine)

        directory.offline = false
        directory.records["u"] = KeyRecord(journalKey: .generate(), recoveryKey: .generate(), uid: "u", now: Date())
        await #expect(throws: KeyDirectoryError.changed) { try await resolver.startNewJournal(uid: "u", replacing: locked) }
        #expect(try store.read(uid: "u") == mine)
    }

    @Test func aKeychainThatWillNotSaveTheNewKeyKeepsTheOld() async throws {
        let store = FullKeyStore()
        let mine = try store.save(uid: "u", journalKey: .generate(), recoveryKey: .generate())
        store.refuses = mine.journalKey
        let directory = MemoryDirectory()
        let locked = KeyRecord(journalKey: .generate(), recoveryKey: .generate(), uid: "u", now: Date())
        directory.records["u"] = locked
        let resolver = KeyResolver(store: store, directory: directory, unpublished: MemoryUnpublishedKeys())
        await #expect(throws: KeyStoreError.keychain(-1)) { try await resolver.startNewJournal(uid: "u", replacing: locked) }
        #expect(try store.read(uid: "u") == mine)
    }
}

@Suite struct WhatAnUpdateReplaced {
    let before = StoredDocument(id: "e", data: [("archived", .bool(false)), ("sealed", .bytes(Data([1, 2])))])

    func update(_ sealed: [UInt8]) -> DocumentWrite {
        DocumentWrite(collection: .vices, id: "e", op: .update, fields: [("sealed", .value(.bytes(Data(sealed))))])
    }

    @Test func theLineTellsAServerThatNeverTookIt() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("outbox-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let sealer = JournalKey.generate().sealer
        try Outbox(directory: dir, uid: "u", sealer: sealer).append(update([3]), action: "habit.edit", replacing: before)
        let replaced = try #require(try Outbox(directory: dir, uid: "u", sealer: sealer).lines().first?.replaced)
        #expect(replaced.stillThere(in: before))
        var landed = before
        landed.data[1].value = .bytes(Data([3]))
        #expect(!replaced.stillThere(in: landed))
        // A field the update did not write says nothing.
        var other = before
        other.data[0].value = .bool(true)
        #expect(replaced.stillThere(in: other))
    }

    @Test func anUpdateThatChangesNothingCannotBeTold() {
        #expect(LedgerLine.Replaced(update([1, 2]), over: before) == nil)
    }
}
