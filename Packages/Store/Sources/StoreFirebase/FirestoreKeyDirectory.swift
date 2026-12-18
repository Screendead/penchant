@preconcurrency import FirebaseFirestore
import Foundation
import Store

/// `keys/{uid}` on the server. The rules let the owner `get` it whether or not it exists.
public struct FirestoreKeyDirectory: KeyDirectory, @unchecked Sendable {
    let db: Firestore

    public init(_ db: Firestore) { self.db = db }

    func ref(_ uid: String) -> DocumentReference { db.collection(StoreCollection.keys.rawValue).document(uid) }

    public func fetch(uid: String) async throws -> KeyRecord? {
        do {
            let snapshot = try await ref(uid).getDocument(source: .server)
            guard snapshot.exists else { return nil }
            guard let record = KeyRecord(FirestoreCoding.document(snapshot)) else { throw KeyDirectoryError.unavailable }
            return record
        } catch let e as NSError where Self.unanswered(e) {
            throw KeyDirectoryError.unavailable
        }
    }

    public func createIfAbsent(uid: String, _ record: KeyRecord) async throws -> KeyRecord {
        let doc = ref(uid)
        let data = FirestoreCoding.data(Writes.keyRecord(uid: uid, record))
        do {
            let kept = try await db.runTransaction { tx, errorPointer -> Any? in
                do {
                    let snapshot = try tx.getDocument(doc)
                    if snapshot.exists, let existing = KeyRecord(FirestoreCoding.document(snapshot)) {
                        return KeyRecordBox(existing)
                    }
                    tx.setData(data, forDocument: doc)
                    return KeyRecordBox(record)
                } catch let error as NSError {
                    errorPointer?.pointee = error
                    return nil
                }
            }
            return (kept as! KeyRecordBox).record
        } catch let e as NSError where Self.unanswered(e) {
            throw KeyDirectoryError.unavailable
        }
    }

    public func replace(uid: String, _ record: KeyRecord, ifKeyID keyID: String) async throws {
        let doc = ref(uid)
        let data = FirestoreCoding.data(Writes.keyRecord(uid: uid, record))
        do {
            let replaced = try await db.runTransaction { tx, errorPointer -> Any? in
                do {
                    let snapshot = try tx.getDocument(doc)
                    guard snapshot.exists, KeyRecord(FirestoreCoding.document(snapshot))?.keyID == keyID else {
                        return false
                    }
                    tx.setData(data, forDocument: doc)
                    return true
                } catch let error as NSError {
                    errorPointer?.pointee = error
                    return nil
                }
            }
            guard replaced as? Bool == true else { throw KeyDirectoryError.changed }
        } catch let e as NSError where Self.unanswered(e) {
            throw KeyDirectoryError.unavailable
        }
    }

    /// Offline, timed out, or refused before the account is ready: the Flutter app treats these as "no answer".
    static func unanswered(_ e: NSError) -> Bool {
        guard e.domain == FirestoreErrorDomain else { return false }
        return [FirestoreErrorCode.unavailable.rawValue, FirestoreErrorCode.deadlineExceeded.rawValue,
                FirestoreErrorCode.permissionDenied.rawValue].contains(e.code)
    }
}

final class KeyRecordBox: NSObject, @unchecked Sendable {
    let record: KeyRecord
    init(_ record: KeyRecord) { self.record = record }
}
