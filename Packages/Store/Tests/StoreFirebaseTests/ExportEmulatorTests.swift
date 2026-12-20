@preconcurrency import FirebaseFirestore
import Foundation
import Store
import StoreFirebase
import Testing

// The export's reads against the emulators (tools/store-emulator-tests.sh): server only, paged by id, opened.

@Suite(.enabled(if: Emulators.enabled), .serialized, .timeLimit(.minutes(1))) struct ExportEmulatorTests {
    @Test func countsPagesByIdAndOpensEveryHabit() async throws {
        try await Emulators.warmUp()
        let h = try Emulators.app("export")
        let uid = try await Emulators.signUp(h)
        let key = JournalKey.generate()
        let names = ["Tea", "Coffee", "Wine", "Beer", "Cola"]
        for (i, name) in names.enumerated() {
            let write = try Writes.createHabit(
                Habit(id: "h\(i)-\(uid)", ownerID: uid, name: name, unit: .item, category: .other), sealer: key.sealer)
            try await h.firestore.collection(write.collection.rawValue).document(write.id).setData(FirestoreCoding.data(write))
        }
        let reader = FirestoreExport(db: h.firestore, uid: uid, sealer: key.sealer, journalKey: key)
        #expect(try await reader.count("vices") == 5)
        for collection in ExportTable.read where collection != "vices" {
            #expect(try await reader.count(collection) == 0, "\(collection)")
        }

        var seen: [ExportDocument] = []
        var cursor: String?
        var pages = 0
        while true {
            let page = try await reader.page(of: "vices", after: cursor, limit: 2)
            seen += page
            pages += 1
            guard page.count == 2, let last = page.last else { break }
            cursor = last.id
        }
        #expect(pages == 3)
        #expect(seen.map(\.id) == seen.map(\.id).sorted())
        #expect(Set(seen.compactMap { $0.opened?["name"]?.string }) == Set(names))
        #expect(try await reader.household() == nil)
    }

    @Test func offlineFailsRatherThanReadTheCache() async throws {
        try await Emulators.warmUp()
        let h = try Emulators.app("export-offline")
        let uid = try await Emulators.signUp(h)
        let key = JournalKey.generate()
        let reader = FirestoreExport(db: h.firestore, uid: uid, sealer: key.sealer, journalKey: key)
        try await h.firestore.disableNetwork()
        await #expect(throws: ExportFailure.offline) { try await reader.page(of: "vices", after: nil, limit: 10) }
        await #expect(throws: ExportFailure.offline) { try await reader.count("vices") }
        try await h.firestore.enableNetwork()
    }
}
