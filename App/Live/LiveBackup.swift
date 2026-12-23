@preconcurrency import FirebaseFirestore
import Foundation
import Store
import StoreFirebase

extension LiveSource {
    var backups: (any BackupSource)? {
        LiveBackups(
            uid: uid, store: store, sealer: sealer, journalKey: journalKey, db: firestore, directory: directory,
            recoveryKeyText: recoveryKeyText)
    }
}

/// Backups from the server's copy: every owned collection the old app saves, plus this app's under `more`, and the
/// household as the old app's backup carries it (`FirestoreStore.householdBackups`), so the file opens in either app.
/// A restore lands the household's kitchen, plans and children in the account's own collections and its batches in
/// the coach state's foods, and never writes under `households/`.
struct LiveBackups: BackupSource, @unchecked Sendable {
    let uid: String
    let store: FirestoreStore
    let sealer: Sealer
    let journalKey: JournalKey
    let db: Firestore
    let directory: FirestoreKeyDirectory
    let recoveryKeyText: String?

    static let saved = BackupFile.oldAppCollections.sorted() + [
        "dayStates", "screenDays", "appState", "shoppingLists", "mealExtras", "dateMarkers", "calls",
    ]

    func make() async -> Result<BackupDraft, BackupProblem> {
        if case .waiting(let n) = await store.state, n > 0 { return .failure(.unsynced(n)) }
        guard let text = recoveryKeyText, case .ok(let bytes) = RecoveryKeyText.parse(text),
            let recoveryKey = try? RecoveryKey(bytes)
        else { return .failure(.noRecoveryKey) }
        let record: KeyRecord
        do {
            guard let fetched = try await directory.fetch(uid: uid) else { return .failure(.failed) }
            record = fetched
        } catch {
            return .failure(Self.problem(error))
        }
        guard record.keyID == journalKey.keyID else { return .failure(.failed) }
        var all = BackupCollections()
        for name in Self.saved {
            do {
                all.append((name, try await documents(name).map { StoredDocument(id: $0.documentID, data: Self.fields($0.data())) }))
            } catch {
                return .failure(Self.problem(error))
            }
        }
        let households: [HouseholdBackup]
        do {
            households = try await store.householdBackups(journalKey: journalKey)
        } catch {
            return .failure(Self.problem(error))
        }
        let (collections, more) = BackupFile.split(all)
        let now = Date()
        let file = BackupFile.write(
            uid: uid, journalKey: journalKey, wrapped: record.wrapped, collections: collections, households: households,
            more: more, createdAtMs: Int64(now.timeIntervalSince1970 * 1000))
        guard let reopened = try? BackupFile.open(file, recoveryKey: recoveryKey),
            reopened.households.map(\.documentCount) == households.map(\.documentCount)
        else { return .failure(.failed) }
        let day = now.formatted(.iso8601.year().month().day())
        return .success(
            BackupDraft(
                file: file, createdAt: now, fileName: "Penchant backup \(day).penchant",
                counts: (collections + more).map { BackupCount(collection: $0.name, documents: $0.documents.count) }))
    }

    /// Every account writes its own app state at launch, so it never counts as something already in the account.
    static let restoredOver: Set<String> = ["appState"]

    func accountIsEmpty() async -> Bool? {
        do {
            for name in Self.saved where !Self.restoredOver.contains(name) {
                let q = db.collection(name).whereField("ownerID", isEqualTo: uid).limit(to: 1)
                if try await !q.getDocuments(source: .server).documents.isEmpty { return false }
            }
            return true
        } catch {
            return nil
        }
    }

    /// `_batchSize` in `lib/backup/restore.dart` on master. The rules allow 20 document reads in a batch and each entry
    /// or urge reads its habit once; a meal is up to 16 KiB and a meal plan up to 256 KiB under a request's 10 MiB.
    static func batchSize(_ collection: String) -> Int {
        switch collection {
        case "activities", "urges": 20
        case "meals": 200
        case "mealPlans": 30
        default: 400
        }
    }

    /// Every document this account owns may be a cut-short run's; none of the account's photos ever is, so one is
    /// enough to refuse on.
    func existingIDs() async throws -> [String: Set<String>] {
        var out: [String: Set<String>] = [:]
        for name in Self.saved + Array(BackupFile.leftOut) where !Self.restoredOver.contains(name) {
            out[name] = Set(try await documents(name, first: BackupFile.leftOut.contains(name) ? 1 : nil).map(\.documentID))
        }
        return out
    }

    /// This account's documents of a collection from the server, a page at a time; at most `first` where given.
    private func documents(_ name: String, first: Int? = nil) async throws -> [QueryDocumentSnapshot] {
        let size = first ?? 500
        var out: [QueryDocumentSnapshot] = []
        var page = db.collection(name).whereField("ownerID", isEqualTo: uid).order(by: FieldPath.documentID()).limit(to: size)
        while true {
            let found = try await page.getDocuments(source: .server).documents
            out += found
            guard first == nil, found.count == size, let last = found.last else { return out }
            page = page.start(afterDocument: last)
        }
    }

    /// Only a server that did not answer is offline; one that refused will refuse again.
    static func problem(_ error: Error) -> BackupProblem {
        if error as? KeyDirectoryError == .unavailable { return .offline }
        let e = error as NSError
        guard e.domain == FirestoreErrorDomain else { return .failed }
        switch FirestoreErrorCode.Code(rawValue: e.code) {
        case .unavailable, .deadlineExceeded: return .offline
        default: return .failed
        }
    }

    /// Run again with the same file after a quit or a lost connection, it writes only what the earlier run did not.
    func restore(_ backup: OpenedBackup) -> AsyncStream<RestoreEvent> {
        let (uid, sealer, db, store) = (uid, sealer, db, store)
        return AsyncStream { out in
            let task = Task {
                guard BackupRestore.unsupported(backup).isEmpty else {
                    out.yield(.failed(.failed))
                    return out.finish()
                }
                let full = BackupRestore.plan(backup, destinationUid: uid, destination: sealer)
                let existing: [String: Set<String>]
                do {
                    existing = try await existingIDs()
                } catch {
                    out.yield(.failed(Self.problem(error)))
                    return out.finish()
                }
                guard let (plan, alreadyThere) = try? full.checked(against: existing) else {
                    out.yield(.failed(.failed))
                    return out.finish()
                }
                var batches: [[RestoreWrite]] = []
                for w in plan.writes where !Self.restoredOver.contains(w.collection) {
                    if let last = batches.last?.last, last.collection == w.collection,
                        batches[batches.count - 1].count < Self.batchSize(w.collection)
                    {
                        batches[batches.count - 1].append(w)
                    } else {
                        batches.append([w])
                    }
                }
                var done = alreadyThere
                out.yield(.progress(done: done, total: full.writes.count))
                for writes in batches {
                    let batch = db.batch()
                    for w in writes {
                        var data = Self.firestore(w.fields)
                        // The delta read's cursor; `stampedCollections` on master.
                        if w.collection == "activities" || w.collection == "dayNotes" {
                            data["updatedAt"] = FieldValue.serverTimestamp()
                        }
                        batch.setData(data, forDocument: db.collection(w.collection).document(w.id))
                    }
                    do {
                        try await batch.commit()
                    } catch {
                        out.yield(.failed(Self.problem(error)))
                        return out.finish()
                    }
                    done += writes.count
                    out.yield(.progress(done: done, total: full.writes.count))
                }
                if let state = plan.writes.first(where: { $0.collection == "appState" }) {
                    guard case .bytes(let sealed)? = state.fields.first(where: { $0.key == "sealed" })?.value,
                        let plaintext = try? sealer.openFile(sealed, context: SealContext.document("appState", uid))
                    else {
                        out.yield(.failed(.failed))
                        return out.finish()
                    }
                    do {
                        try await store.replaceAppState(plaintext)
                    } catch {
                        out.yield(.failed(Self.problem(error)))
                        return out.finish()
                    }
                    done += 1
                    out.yield(.progress(done: done, total: full.writes.count))
                }
                var skipped: [String: Int] = [:]
                for (reason, n) in plan.skipped { skipped[reason.words] = n }
                if plan.trimmed > 0 { skipped[RestoreFlow.trimmedKey] = plan.trimmed }
                out.yield(.finished(restored: full.writes.count, skipped: skipped))
                out.finish()
            }
            out.onTermination = { _ in task.cancel() }
        }
    }

    // Firestore's values as the store's; StoreFirebase's own coding is internal to it.
    static func fields(_ data: [String: Any]) -> StoredFields { data.keys.sorted().map { ($0, stored(data[$0]!)) } }

    static func stored(_ v: Any) -> StoredValue {
        switch v {
        case let t as FirebaseFirestore.Timestamp: return .timestamp(seconds: t.seconds, nanoseconds: Int64(t.nanoseconds))
        case let d as Data: return .bytes(d)
        case let s as String: return .string(s)
        case let n as NSNumber:
            if CFGetTypeID(n) == CFBooleanGetTypeID() { return .bool(n.boolValue) }
            return CFNumberIsFloatType(n) ? .double(n.doubleValue) : .int(n.int64Value)
        case let a as [Any]: return .array(a.map(stored))
        case let m as [String: Any]: return .map(fields(m))
        default: return .null
        }
    }

    static func firestore(_ fields: StoredFields) -> [String: Any] {
        Dictionary(fields.map { ($0.key, firestore($0.value)) }) { $1 }
    }

    static func firestore(_ v: StoredValue) -> Any {
        switch v {
        case .null: NSNull()
        case .bool(let b): b
        case .int(let i): NSNumber(value: i)
        case .double(let d): NSNumber(value: d)
        case .string(let s): s
        case .timestamp(let s, let n): FirebaseFirestore.Timestamp(seconds: s, nanoseconds: Int32(n))
        case .bytes(let d): d
        case .array(let a): a.map(firestore)
        case .map(let m): firestore(m)
        }
    }
}
