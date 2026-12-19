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

/// Backups from the server's copy: every owned collection the old app saves, plus this app's under `more`. A
/// household's shelves are not read yet, so a member's file holds only their own documents.
struct LiveBackups: BackupSource, @unchecked Sendable {
    let uid: String
    let store: FirestoreStore
    let sealer: Sealer
    let journalKey: JournalKey
    let db: Firestore
    let directory: FirestoreKeyDirectory
    let recoveryKeyText: String?

    static let saved = BackupFile.oldAppCollections.sorted() + ["dayStates"]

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
            return .failure(.offline)
        }
        guard record.keyID == journalKey.keyID else { return .failure(.failed) }
        var all = BackupCollections()
        for name in Self.saved {
            do {
                let docs = try await db.collection(name).whereField("ownerID", isEqualTo: uid).getDocuments(source: .server)
                all.append((name, docs.documents.map { StoredDocument(id: $0.documentID, data: Self.fields($0.data())) }))
            } catch {
                return .failure(.offline)
            }
        }
        let (collections, more) = BackupFile.split(all)
        let now = Date()
        let file = BackupFile.write(
            uid: uid, journalKey: journalKey, wrapped: record.wrapped, collections: collections, more: more,
            createdAtMs: Int64(now.timeIntervalSince1970 * 1000))
        guard (try? BackupFile.open(file, recoveryKey: recoveryKey)) != nil else { return .failure(.failed) }
        let day = now.formatted(.iso8601.year().month().day())
        return .success(
            BackupDraft(
                file: file, createdAt: now, fileName: "Penchant backup \(day).penchant",
                counts: (collections + more).map { BackupCount(collection: $0.name, documents: $0.documents.count) }))
    }

    func accountIsEmpty() async -> Bool? {
        do {
            for name in Self.saved {
                let q = db.collection(name).whereField("ownerID", isEqualTo: uid).limit(to: 1)
                if try await !q.getDocuments(source: .server).documents.isEmpty { return false }
            }
            return true
        } catch {
            return nil
        }
    }

    func restore(_ backup: OpenedBackup) -> AsyncStream<RestoreEvent> {
        let (uid, sealer, db) = (uid, sealer, db)
        return AsyncStream { out in
            let task = Task {
                guard BackupRestore.unsupported(backup).isEmpty else {
                    out.yield(.failed(.failed))
                    return out.finish()
                }
                let plan = BackupRestore.plan(backup, destinationUid: uid, destination: sealer)
                let habits = plan.writes.filter { $0.collection == "vices" }
                let rest = plan.writes.filter { $0.collection != "vices" }
                var batches = stride(from: 0, to: habits.count, by: 400).map { Array(habits[$0..<min($0 + 400, habits.count)]) }
                batches += stride(from: 0, to: rest.count, by: 20).map { Array(rest[$0..<min($0 + 20, rest.count)]) }
                var done = 0
                for writes in batches {
                    let batch = db.batch()
                    for w in writes {
                        batch.setData(Self.firestore(w.fields), forDocument: db.collection(w.collection).document(w.id))
                    }
                    do {
                        try await batch.commit()
                    } catch {
                        out.yield(.failed(.offline))
                        return out.finish()
                    }
                    done += writes.count
                    out.yield(.progress(done: done, total: plan.writes.count))
                }
                var skipped: [String: Int] = [:]
                for (reason, n) in plan.skipped { skipped[reason.words] = n }
                out.yield(.finished(restored: plan.writes.count, skipped: skipped))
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
