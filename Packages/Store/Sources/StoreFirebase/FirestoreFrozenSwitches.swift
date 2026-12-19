@preconcurrency import FirebaseFirestore
import Foundation
import Store

/// The frozen app's coach switches on the server. One transaction, so the `rev` the rules check is the one read,
/// and both documents change together or not at all.
public struct FirestoreFrozenSwitches: FrozenSwitchStore, @unchecked Sendable {
    let db: Firestore

    public init(_ db: Firestore) { self.db = db }

    public func turnOff(_ off: FrozenShares, uid: String, sealer: Sealer) async throws {
        guard !off.isEmpty else { return }
        let state = db.collection("coachState").document(uid)
        let profile = db.collection("trainingProfiles").document(uid)
        let refusal = RefusalBox()
        do {
            _ = try await db.runTransaction { tx, errorPointer -> Any? in
                do {
                    let s = try tx.getDocument(state)
                    let p = try tx.getDocument(profile)
                    let stateFields = try FrozenSwitches.coachStateUpdate(
                        s.exists ? FirestoreCoding.document(s) : nil, uid: uid, off: off, sealer: sealer)
                    let profileFields = try FrozenSwitches.trainingProfileUpdate(
                        p.exists ? FirestoreCoding.document(p) : nil, uid: uid, off: off, sealer: sealer)
                    if let stateFields { tx.updateData(Self.data(stateFields), forDocument: state) }
                    if let profileFields { tx.updateData(Self.data(profileFields), forDocument: profile) }
                    return nil
                } catch let r as FrozenSwitchesRefusal {
                    refusal.value = r
                    errorPointer?.pointee = NSError(domain: "FrozenSwitches", code: 1)
                    return nil
                } catch let error as NSError {
                    errorPointer?.pointee = error
                    return nil
                }
            }
        } catch {
            throw refusal.value ?? error
        }
    }

    static func data(_ fields: [(name: String, value: StoredValue)]) -> [String: Any] {
        Dictionary(fields.map { ($0.name, FirestoreCoding.firestore($0.value)) }) { $1 }
    }
}

final class RefusalBox: @unchecked Sendable {
    var value: FrozenSwitchesRefusal?
}
