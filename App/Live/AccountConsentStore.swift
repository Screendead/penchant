import CoachPhone
@preconcurrency import FirebaseFirestore
import Foundation

/// The consent in `accountState/{uid}.consent`, one for all the person's devices, with this phone's copy so the gates
/// answer offline. Plaintext `{version, areas, at}`; withdrawing deletes the field and keeps the document.
final class AccountConsentStore: ConsentStoring, @unchecked Sendable {
    private let uid: String
    private let document: DocumentReference
    private let cache: DeviceConsentStore
    private let lock = NSLock()
    private var last: Task<Void, Never>?
    /// The server refused this phone's copy. The SDK takes the change back, which is itself a snapshot, so sending on
    /// that one would never end: the next choice or the next launch tries again.
    private var refused = false

    init(uid: String, firestore: Firestore, cache: DeviceConsentStore) {
        self.uid = uid
        self.cache = cache
        document = firestore.collection("accountState").document(uid)
    }

    // A record kept only on this phone by a build before this store has never reached the server: it is sent up
    // once. After that, a server document without consent means it was withdrawn on another phone.
    private var uploadedKey: String { "coachConsentUploaded.\(uid)" }
    // A change this phone made that the server has not acknowledged; the server's older copy must not undo it.
    private var dirtyKey: String { "coachConsentDirty.\(uid)" }

    private func flag(_ key: String) -> Bool { cache.defaults?.bool(forKey: key) ?? false }
    private func setFlag(_ key: String, _ on: Bool) { cache.defaults?.set(on, forKey: key) }

    func load() -> ConsentRecord? { cache.load() }

    func save(_ record: ConsentRecord?) {
        cache.save(record)
        setFlag(dirtyKey, true)
        lock.withLock { refused = false }
        push(record)
    }

    func changes() -> AsyncStream<ConsentRecord?> {
        AsyncStream { continuation in
            let registration = document.addSnapshotListener(includeMetadataChanges: true) { [weak self] snapshot, _ in
                guard let self, let snapshot, !snapshot.metadata.isFromCache, !snapshot.metadata.hasPendingWrites else {
                    return
                }
                if self.flag(self.dirtyKey) {
                    if self.lock.withLock({ !self.refused }) { self.push(self.cache.load()) }
                    return
                }
                let server = snapshot.data()?["consent"].flatMap(Self.record)
                if server == nil, !self.flag(self.uploadedKey) {
                    if let local = self.cache.load() { return self.push(local) }
                }
                self.setFlag(self.uploadedKey, true)
                self.cache.save(server)
                continuation.yield(server)
            }
            continuation.onTermination = { _ in registration.remove() }
        }
    }

    /// Writes one change after the one before it. Only `consent` changes on an existing document, as the rules
    /// allow; a new one carries `ownerID` and `createdAt`.
    private func push(_ record: ConsentRecord?) {
        lock.withLock {
            let before = last
            last = Task { [weak self] in
                await before?.value
                guard let self else { return }
                do {
                    let existing = try await self.document.getDocument()
                    if existing.exists {
                        let consent: Any = record.map(Self.fields) ?? FieldValue.delete()
                        try await self.document.updateData(["consent": consent])
                    } else if let record {
                        try await self.document.setData([
                            "ownerID": self.uid, "createdAt": FieldValue.serverTimestamp(), "consent": Self.fields(record),
                        ])
                    }
                    self.setFlag(self.uploadedKey, true)
                    self.setFlag(self.dirtyKey, false)
                } catch {
                    // Stays dirty: the next server snapshot sends this phone's copy again.
                    let code = (error as NSError).domain == FirestoreErrorDomain ? (error as NSError).code : nil
                    if code != FirestoreErrorCode.unavailable.rawValue { self.lock.withLock { self.refused = true } }
                }
            }
        }
    }

    static func fields(_ record: ConsentRecord) -> [String: Any] {
        ["version": record.version, "areas": record.areas.map(\.rawValue).sorted(), "at": record.at]
    }

    static func record(_ value: Any) -> ConsentRecord? {
        guard let map = value as? [String: Any], let version = (map["version"] as? NSNumber)?.intValue,
            let at = (map["at"] as? NSNumber)?.int64Value, let raw = map["areas"] as? [String]
        else { return nil }
        var record = ConsentRecord(
            version: version, areas: Set(raw.compactMap(CoachArea.init(rawValue:))),
            at: Date(timeIntervalSince1970: TimeInterval(at) / 1000))
        record.at = at
        return record
    }
}
