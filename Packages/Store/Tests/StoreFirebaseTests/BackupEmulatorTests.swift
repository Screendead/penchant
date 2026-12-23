@preconcurrency import FirebaseAuth
@preconcurrency import FirebaseFirestore
import Foundation
import Store
import Testing

@testable import StoreFirebase

// A backup made from one account and restored into another, on the emulators under the repo's firestore.rules
// (tools/store-emulator-tests.sh): what a person has if they lose their account.

private struct Person {
    let h: FirebaseHandles
    let uid: String
    let keys: StoredKey
    let store: FirestoreStore
    let backup: AccountBackup

    var sealer: Sealer { keys.journalKey.sealer }

    static func make(_ label: String) async throws -> Person {
        let h = try Emulators.app(label)
        let uid = try await Emulators.signUp(h)
        let resolver = KeyResolver(
            store: MemoryJournalKeyStore(), directory: FirestoreKeyDirectory(h.firestore), unpublished: MemoryUnpublishedKeys())
        guard case .ready(let keys) = try await resolver.resolve(uid: uid) else { throw CancellationError() }
        let store = try FirestoreStore(
            handles: h, uid: uid, sealer: keys.journalKey.sealer,
            outboxDirectory: FileManager.default.temporaryDirectory.appendingPathComponent("backup-\(UUID().uuidString)"))
        let backup = AccountBackup(
            uid: uid, store: store, sealer: keys.journalKey.sealer, journalKey: keys.journalKey, db: h.firestore,
            recoveryKeyText: keys.recoveryKey.map { RecoveryKeyText.format($0.bytes) })
        return Person(h: h, uid: uid, keys: keys, store: store, backup: backup)
    }

    func idle() async throws {
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline {
            let state = await store.state
            if state == .idle { return }
            if case .refused(let r) = state { Issue.record("refused: \(r.map { "\($0.line.collection) \($0.code)" })") }
            try await Task.sleep(for: .milliseconds(50))
        }
        Issue.record("writes still waiting")
    }

    func habits() async throws -> [Habit] { try await store.currentHabits() }

    /// What a run of `restore` said last.
    func restore(_ file: OpenedBackup) async -> RestoreEvent? {
        var last: RestoreEvent?
        for await event in backup.restore(file) { last = event }
        return last
    }
}

@Suite(.enabled(if: Emulators.enabled), .serialized, .timeLimit(.minutes(2))) struct BackupEmulator {
    init() async throws { try await Emulators.warmUp() }

    @Test func aJournalComesBackWholeInAnotherAccount() async throws {
        let from = try await Person.make("backup-from")
        let wine = Habit(id: "wine-\(from.uid)", ownerID: from.uid, name: "Wine", unit: .drink, category: .alcohol)
        try await from.store.apply(Writes.createHabit(wine, sealer: from.sealer), action: "habit.create")
        // More than one batch of entries, each of which the rules check against its habit.
        for n in 0..<45 {
            try await from.store.apply(
                Writes.createEntry(
                    id: "e\(n)-\(from.uid)", ownerID: from.uid, viceID: wine.id, measure: Measure.whole(1 + n % 3).stored(),
                    createdAt: Date(timeIntervalSince1970: 1_797_000_000 + Double(n) * 3600),
                    content: EntryContent(JSONObject(["note": .string("glass \(n)")]), keepRest: true), sealer: from.sealer),
                action: "entry.log")
        }
        _ = try await from.store.applyRevState(
            Writes.appState(uid: from.uid, plaintext: Data(#"{"theme":"neon"}"#.utf8), rev: 1, createdAt: Date(), sealer: from.sealer),
            basedOn: nil, action: "settings")
        try await from.idle()

        let draft = try await from.backup.make().get()
        #expect(draft.counts.first { $0.collection == "activities" }?.documents == 45)
        let key = try #require(from.keys.recoveryKey)
        let file = try BackupFile.open(draft.file, recoveryKey: key)

        let to = try await Person.make("backup-to")
        #expect(await to.backup.accountIsEmpty() == .success(true))
        let said = await to.restore(file)
        guard case .finished(let restored, let skipped)? = said else {
            Issue.record("the restore said \(String(describing: said))")
            return
        }
        #expect(restored == 47)
        #expect(skipped.isEmpty)
        #expect(await to.backup.accountIsEmpty() == .success(false))

        // Read by the new account's key, not the old one's.
        #expect(try await to.habits().map(\.name) == ["Wine"])
        let docs = try await to.h.firestore.collection("activities").whereField("ownerID", isEqualTo: to.uid)
            .getDocuments(source: .server).documents.map(FirestoreCoding.document)
        let entries = docs.map { Entry(id: $0.id, document: $0, opened: DocumentContent.open($0, collection: "activities", sealer: to.sealer)) }
        #expect(entries.count == 45)
        #expect(Set(entries.compactMap(\.content.note)) == Set((0..<45).map { "glass \($0)" }))
        #expect(Set(entries.map(\.viceID)) == Set(try await to.habits().map(\.id)))
        let state = try #require(try await to.store.appState())
        #expect(String(decoding: state.plaintext, as: UTF8.self).contains("neon"))

        // The same file again finds everything there and adds nothing.
        guard case .finished? = await to.restore(file) else {
            Issue.record("the second run did not finish")
            return
        }
        let after = try await to.h.firestore.collection("activities").whereField("ownerID", isEqualTo: to.uid)
            .getDocuments(source: .server).count
        #expect(after == 45)
    }

    @Test func aRestoreNeverMixesTwoJournals() async throws {
        let from = try await Person.make("mix-from")
        try await from.store.apply(
            Writes.createHabit(Habit(id: "a-\(from.uid)", ownerID: from.uid, name: "Wine", unit: .drink, category: .alcohol), sealer: from.sealer),
            action: "habit.create")
        try await from.idle()
        let file = try BackupFile.open(try await from.backup.make().get().file, recoveryKey: try #require(from.keys.recoveryKey))

        let to = try await Person.make("mix-to")
        try await to.store.apply(
            Writes.createHabit(Habit(id: "b-\(to.uid)", ownerID: to.uid, name: "Coffee", unit: .drink, category: .caffeine), sealer: to.sealer),
            action: "habit.create")
        try await to.idle()
        #expect(await to.restore(file) == .failed(.failed))
        #expect(try await to.habits().map(\.name) == ["Coffee"])
    }

    @Test func aBackupWaitsForWhatTheServerHasNotGot() async throws {
        let p = try await Person.make("backup-offline")
        try await p.h.firestore.disableNetwork()
        try await p.store.apply(
            Writes.createHabit(Habit(id: "c-\(p.uid)", ownerID: p.uid, name: "Tea", unit: .drink, category: .caffeine), sealer: p.sealer),
            action: "habit.create")
        #expect(await p.backup.make() == .failure(.unsynced(1)))
        #expect(await p.backup.accountIsEmpty() == .failure(.offline))
    }
}
