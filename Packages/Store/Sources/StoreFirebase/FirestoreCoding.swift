@preconcurrency import FirebaseFirestore
import Foundation
import Store

/// Between Firestore's values and the store's typed ones. Firestore hands back an `NSNumber` for integers and
/// doubles alike; the number's own type keeps them apart, which the rules (`quantity is int`) and the Flutter app
/// both care about.
public enum FirestoreCoding {
    static func stored(_ v: Any) -> StoredValue {
        switch v {
        case is NSNull: return .null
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

    /// Fields in key order: Firestore keeps none.
    static func fields(_ data: [String: Any]) -> StoredFields {
        data.keys.sorted().map { ($0, stored(data[$0]!)) }
    }

    static func document(_ snapshot: DocumentSnapshot) -> StoredDocument {
        StoredDocument(id: snapshot.documentID, data: fields(snapshot.data(with: .estimate) ?? [:]))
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
        case .map(let m): data(m)
        }
    }

    static func firestore(_ v: WriteValue) -> Any {
        switch v {
        case .value(let s): firestore(s)
        case .serverTime: FieldValue.serverTimestamp()
        case .delete: FieldValue.delete()
        }
    }

    static func data(_ fields: StoredFields) -> [String: Any] {
        Dictionary(fields.map { ($0.key, firestore($0.value)) }) { $1 }
    }

    /// A write as Firestore takes it. Public for the emulator rules test, which adds a field the store never would.
    public static func data(_ w: DocumentWrite) -> [String: Any] {
        Dictionary(w.fields.map { ($0.name, firestore($0.value)) }) { $1 }
    }
}
