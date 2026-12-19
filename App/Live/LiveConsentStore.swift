import CoachPhone
@preconcurrency import FirebaseFirestore
import Foundation
import Store
import StoreFirebase

/// The account's consent, and the frozen app's coach switches it turns off when areas are unticked.
struct LiveConsentStore: ConsentStoring, FrozenSwitching, @unchecked Sendable {
    let consent: AccountConsentStore
    let switches: FirestoreFrozenSwitches
    let uid: String
    let sealer: Sealer

    func load() -> ConsentRecord? { consent.load() }
    func save(_ record: ConsentRecord?) { consent.save(record) }
    func changes() -> AsyncStream<ConsentRecord?> { consent.changes() }
    func settle() async { await consent.settle() }

    func turnOff(_ off: FrozenShares) async throws { try await switches.turnOff(off, uid: uid, sealer: sealer) }
}
