@preconcurrency import FirebaseFirestore
import Foundation
import Store
import Testing

import StoreFirebase

// One habit's history paged newest first over the activities `viceID, ownerID, createdAt` index, and the
// synced-through mark: set by a confirmed read, kept across a relaunch, and what lets an offline read of a covered
// range stand (tools/store-emulator-tests.sh).

private func tempDir(_ label: String) -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("\(label)-\(UUID().uuidString)")
}

/// A habit and one entry at each of `times`, written straight to the emulator and acknowledged by it.
private func seed(_ db: Firestore, uid: String, habit: String, times: [Date], sealer: Sealer) async throws -> [String] {
    let h = Habit(id: habit, ownerID: uid, name: "Coffee", unit: .drink, category: .caffeine)
    let made = try Writes.createHabit(h, sealer: sealer)
    try await db.collection(made.collection.rawValue).document(made.id).setData(FirestoreCoding.data(made))
    var ids: [String] = []
    for (i, at) in times.enumerated() {
        let id = "\(habit)-e\(i)"
        let w = try Writes.createEntry(
            id: id, ownerID: uid, viceID: habit, measure: Measure.whole(1).stored(), createdAt: at,
            content: EntryContent(JSONObject(), keepRest: true), sealer: sealer)
        try await db.collection(w.collection.rawValue).document(w.id).setData(FirestoreCoding.data(w))
        ids.append(id)
    }
    return ids
}

/// The first state `stream` yields that the server confirmed; nil after `seconds`.
private func firstConfirmed<T: Sendable>(_ stream: AsyncStream<ReadState<T>>, seconds: Double = 10) async -> [Row<T>]? {
    let reader = Task { () -> [Row<T>]? in
        for await state in stream { if case .rows(let rows, fromCache: false) = state { return rows } }
        return nil
    }
    let timer = Task {
        try? await Task.sleep(for: .seconds(seconds))
        reader.cancel()
    }
    defer { timer.cancel() }
    return await reader.value
}

@Suite(.enabled(if: Emulators.enabled), .serialized, .timeLimit(.minutes(3))) struct CoverageEmulator {
    @Test func aHabitsHistoryPagesNewestFirstAndTheNextPageStartsAtTheLastRow() async throws {
        try await Emulators.warmUp()
        let h = try Emulators.app("pages")
        let uid = try await Emulators.signUp(h)
        let sealer = JournalKey.generate().sealer
        let base = Date(timeIntervalSince1970: 1_790_000_000)
        // Two entries share a time across the first page's end: the cursor is at-or-before, so neither is lost.
        let times = [0, 60, 60, 120, 180].map { base.addingTimeInterval(Double($0)) }
        let ids = try await seed(h.firestore, uid: uid, habit: "p-\(uid)", times: times, sealer: sealer)
        _ = try await seed(h.firestore, uid: uid, habit: "q-\(uid)", times: [base.addingTimeInterval(90)], sealer: sealer)
        let store = try FirestoreStore(handles: h, uid: uid, sealer: sealer, outboxDirectory: tempDir("pages-outbox"))

        var held: [String] = []
        var through: Store.Timestamp?
        var pages = 0
        while pages < 10 {
            guard case .rows(let rows, let fromCache) = await store.habitEntries(habitID: "p-\(uid)", through: through, limit: 3)
            else {
                Issue.record("the page read failed")
                return
            }
            #expect(!fromCache)
            let fresh = rows.filter { !held.contains($0.id) }
            held += fresh.map(\.id)
            pages += 1
            if rows.count < 3 || fresh.isEmpty { break }
            through = rows.last?.value.createdAt
        }
        #expect(Set(held) == Set(ids), "every entry of the habit, and none of the other's")
        #expect(held.count == ids.count)
        let order = held.map { id in times[ids.firstIndex(of: id)!] }
        #expect(order == order.sorted(by: >), "newest first")
    }

    @Test func aConfirmedReadSetsTheMarkWhichOutlastsARelaunchAndCoversAnOfflineRead() async throws {
        try await Emulators.warmUp()
        let h = try Emulators.app("mark", persistent: true)
        let uid = try await Emulators.signUp(h)
        let sealer = JournalKey.generate().sealer
        let files = tempDir("mark-device")
        let now = Date()
        let from = now.addingTimeInterval(-30 * 86400)
        let ids = try await seed(
            h.firestore, uid: uid, habit: "m-\(uid)",
            times: [now.addingTimeInterval(-20 * 86400), now.addingTimeInterval(-86400)], sealer: sealer)
        let store = try FirestoreStore(
            handles: h, uid: uid, sealer: sealer, outboxDirectory: tempDir("mark-outbox"), deviceFiles: files)
        #expect(store.syncedThrough.entries == nil)

        // An older range confirmed before any range reaching the present is not yet whole.
        let older = now.addingTimeInterval(-60 * 86400)
        #expect(await firstConfirmed(store.entries(from: older, to: from)) != nil)
        #expect(store.syncedThrough.entries == nil)

        let rows = await firstConfirmed(store.entries(from: from, to: .distantFuture))
        #expect(rows.map { Set($0.map(\.id)) } == Set(ids))
        #expect(store.syncedThrough.entries == older, "the window joined the older range already confirmed")

        // A relaunch reads the mark back from its sealed file.
        let again = SyncedThrough(directory: files, uid: uid, sealer: sealer)
        #expect(again.entries == older)
        #expect(SyncedThrough(directory: files, uid: "someone-else", sealer: sealer).entries == nil)

        try await h.firestore.disableNetwork()
        let cached = await store.cachedEntries(from: older, to: .distantFuture)
        #expect(cached.map { Set($0.map(\.id)) } == Set(ids))
        // Offline snapshots come from the cache and leave the mark where it was.
        var offline: ReadState<Entry>?
        for await state in store.entries(from: now.addingTimeInterval(-90 * 86400), to: .distantFuture) {
            offline = state
            break
        }
        if case .rows(_, let fromCache)? = offline { #expect(fromCache) } else { Issue.record("no offline snapshot") }
        #expect(store.syncedThrough.entries == older)
        try await h.firestore.enableNetwork()
    }
}
