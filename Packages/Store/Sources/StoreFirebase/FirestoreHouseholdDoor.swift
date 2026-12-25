@preconcurrency import FirebaseFirestore
import Foundation
import Store

// lib/household/household_service.dart, household_remote.dart, household_lifecycle.dart and household_bring_in.dart on
// master, write for write: the same batches, the same fields, the same ids. The rules accept nothing else.

extension FirestoreStore {
    /// Start, pair, join and leave for this account, opening households with `journalKey`.
    public nonisolated func householdDoor(journalKey: JournalKey, timeZone: TimeZone = .current) -> any HouseholdDoor {
        FirestoreHouseholdDoor(uid: uid, db: db, journalKey: journalKey, timeZone: timeZone, now: { Date() })
    }
}

/// The ids of the invites this phone made, kept for delete account: the rules let nobody list invites, and one never
/// used names its maker until someone deletes it.
enum MadeInvites {
    private static func key(_ uid: String) -> String { "householdInvites.\(uid)" }

    static func ids(_ uid: String, _ defaults: UserDefaults = .standard) -> [String] { defaults.stringArray(forKey: key(uid)) ?? [] }

    static func add(_ id: String, uid: String, _ defaults: UserDefaults = .standard) {
        defaults.set(Array((ids(uid, defaults) + [id]).suffix(50)), forKey: key(uid))
    }
}

struct FirestoreHouseholdDoor: HouseholdDoor, @unchecked Sendable {
    let uid: String
    let db: Firestore
    let journalKey: JournalKey
    let timeZone: TimeZone
    let now: @Sendable () -> Date

    /// Each delete under a household checks membership with one `get`; the rules allow 20 access calls in a batch.
    static let deleteBatch = 9
    /// The shelves only the Swift app writes. Their rules may not be deployed yet, so no step that the frozen app
    /// also takes waits on them.
    static let swiftShelves = HouseholdShelfName.everyShelf.filter { !frozenShelves.contains($0) }
    static let frozenShelves = HouseholdShelfName.allCases.map(\.rawValue)

    private var households: CollectionReference { db.collection("households") }
    private func home(_ hid: String) -> DocumentReference { households.document(hid) }
    private func wrapRef(_ hid: String) -> DocumentReference { home(hid).collection("keys").document(uid) }
    private func inviteRef(_ id: String) -> DocumentReference { db.collection("householdInvites").document(id) }

    // MARK: Start and invite

    func create() async throws(HouseholdRefusal) -> HouseholdOpened {
        guard try await mine().isEmpty else { throw .alreadyInHousehold }
        return try await create(hid: households.document().documentID)
    }

    private func create(hid: String) async throws(HouseholdRefusal) -> HouseholdOpened {
        let key = HouseholdKey.generate()
        let batch = db.batch()
        batch.setData(
            [
                "members": [uid], "createdBy": uid, "createdAt": FieldValue.serverTimestamp(), "keyID": key.keyID,
            ], forDocument: home(hid))
        batch.setData(wrapFields(key.wrap(for: journalKey, hid: hid, uid: uid)), forDocument: wrapRef(hid))
        try await commit(batch)
        let record = HouseholdRecord(
            hid: hid, members: [uid], createdBy: uid, keyID: key.keyID, createdAtMs: Int64(now().timeIntervalSince1970 * 1000))
        return HouseholdOpened(record: record, key: key)
    }

    func invite(to household: HouseholdOpened, sent: Bool) async throws(HouseholdRefusal) -> ShownInvite {
        let invite = HouseholdInvite.generate()
        let expiresAt = now().addingTimeInterval(sent ? ShownInvite.sentFor : ShownInvite.shownFor)
        // Before it is made: one the phone does not know of is one an erase cannot find.
        MadeInvites.add(invite.inviteID, uid: uid)
        do {
            try await inviteRef(invite.inviteID).setData([
                "hid": household.hid, "sealedKey": invite.seal(household.key, hid: household.hid), "createdBy": uid,
                "createdAt": FieldValue.serverTimestamp(), "expiresAt": Timestamp(date: expiresAt),
            ])
        } catch {
            throw Self.refusal(error)
        }
        return ShownInvite(invite: invite, expiresAt: expiresAt)
    }

    func cancel(_ invite: ShownInvite, in household: HouseholdOpened) async {
        try? await inviteRef(invite.invite.inviteID).delete()
    }

    // MARK: Join

    func join(with invite: HouseholdInvite) async throws(HouseholdRefusal) -> HouseholdOpened {
        let data: [String: Any]?
        do {
            data = try await inviteRef(invite.inviteID).getDocument(source: .server).data()
        } catch {
            throw Self.refusal(error)
        }
        guard let data, let hid = data["hid"] as? String, let sealedKey = data["sealedKey"] as? Data,
            let createdBy = data["createdBy"] as? String, let expiresAt = (data["expiresAt"] as? Timestamp)?.dateValue()
        else { throw .inviteGone }
        guard expiresAt > now() else { throw .inviteExpired }
        guard let key = try? invite.open(sealedKey, hid: hid) else { throw .wrongCode }
        let records = try await mine()
        let repairing = records.contains { $0.hid == hid }
        if !repairing && !records.isEmpty { throw .alreadyInHousehold }
        let batch = db.batch()
        if !repairing {
            batch.updateData(
                ["members": FieldValue.arrayUnion([uid]), "joinedWith": invite.inviteID], forDocument: home(hid))
        }
        batch.setData(wrapFields(key.wrap(for: journalKey, hid: hid, uid: uid)), forDocument: wrapRef(hid))
        batch.deleteDocument(inviteRef(invite.inviteID))
        do {
            try await batch.commit()
        } catch {
            throw Self.refusal(error)
        }
        // Read by id: the members query can miss a membership this new. A household not readable yet is no mismatch.
        guard let joined = try? await record(hid) else {
            return HouseholdOpened(
                record: HouseholdRecord(hid: hid, members: [createdBy, uid], createdBy: createdBy, keyID: key.keyID, createdAtMs: nil),
                key: key)
        }
        if joined.record.keyID != key.keyID {
            if !repairing { try? await leaveOrDissolve(joined.record) }
            throw .keyMismatch
        }
        return HouseholdOpened(record: joined.record, key: key)
    }

    // MARK: Bring in and copy out

    func bringIn(to household: HouseholdOpened) async throws(HouseholdRefusal) {
        if await owedMove(in: household) != nil { return }
        guard try await !isBroughtIn(household) else { return }
        let children = try await own("dependents")
        let items = try await own("kitchenItems")
        let heldChildren = Set(
            try await shelf(household.hid, "dependents").compactMap { d -> Data? in
                if children.contains(where: { HouseholdIDs.broughtIn(uid: uid, shelf: "dependents", sourceID: $0.id) == d.id }) {
                    return nil
                }
                return open(d, in: household, shelf: "dependents").flatMap { try? JSON.decode($0) }.flatMap(Dependent.read)
                    .map { JSON.encode(.object($0.json)) }
            })
        for child in children {
            guard let body = child.body, let parsed = (try? JSON.decode(body)).flatMap(Dependent.read),
                !heldChildren.contains(JSON.encode(.object(parsed.json)))
            else { continue }
            try await createIfAbsent(
                household, shelf: "dependents", id: HouseholdIDs.broughtIn(uid: uid, shelf: "dependents", sourceID: child.id),
                plaintext: body, createdAt: child.createdAt)
        }
        if !items.isEmpty {
            let mineIDs = Set(items.map { HouseholdIDs.broughtIn(uid: uid, shelf: "kitchenItems", sourceID: $0.id) })
            let there = Set(
                try await shelf(household.hid, "kitchenItems").compactMap { d -> String? in
                    guard !mineIDs.contains(d.id) else { return nil }
                    return kitchenItem(open(d, in: household, shelf: "kitchenItems"))?.bringInKey
                })
            for item in items {
                guard let body = item.body, let parsed = kitchenItem(body), !there.contains(parsed.bringInKey) else { continue }
                try await createIfAbsent(
                    household, shelf: "kitchenItems",
                    id: HouseholdIDs.broughtIn(uid: uid, shelf: "kitchenItems", sourceID: item.id), plaintext: body,
                    createdAt: item.createdAt)
            }
        }
        try await changeLedger(household) { $0.members.contains(uid) ? nil : $0.adding(uid) }
    }

    func copyOut(of household: HouseholdOpened) async throws(HouseholdRefusal) -> Int {
        let broughtIn = try await isBroughtIn(household)
        var ownItems: [String: OwnDoc] = [:]
        for i in try await own("kitchenItems") { ownItems[HouseholdIDs.broughtIn(uid: uid, shelf: "kitchenItems", sourceID: i.id)] = i }
        var ownChildren: [String: OwnDoc] = [:]
        for c in try await own("dependents") { ownChildren[HouseholdIDs.broughtIn(uid: uid, shelf: "dependents", sourceID: c.id)] = c }
        var written = 0
        var copies = Set<String>()
        for d in try await shelf(household.hid, "kitchenItems") {
            guard let body = open(d, in: household, shelf: "kitchenItems"), let item = kitchenItem(body) else { continue }
            let copied = HouseholdIDs.copied(shelf: "kitchenItems", id: d.id)
            copies.insert(copied)
            let mine = ownItems.removeValue(forKey: d.id)
            try await putOwn(
                "kitchenItems", id: mine?.id ?? copied, plaintext: body,
                createdAt: mine?.createdAt ?? d.createdAt ?? Date(timeIntervalSince1970: Double(item.atMs) / 1000),
                creates: mine == nil)
            written += 1
        }
        if broughtIn {
            for gone in ownItems.values where !copies.contains(gone.id) {
                do { try await db.collection("kitchenItems").document(gone.id).delete() } catch { throw Self.refusal(error) }
                written += 1
            }
        }
        for d in try await shelf(household.hid, "mealPlans") {
            guard let body = open(d, in: household, shelf: "mealPlans"), let day = DayKey(parsing: d.id),
                (try? JSON.decode(body)).flatMap({ MealPlan.read($0) }) != nil
            else { continue }
            try await putOwn(
                "mealPlans", id: HouseholdIDs.copied(shelf: "mealPlans", id: d.id), plaintext: body, createdAt: midnight(day),
                creates: true)
            written += 1
        }
        for d in try await shelf(household.hid, "dependents") {
            guard let body = open(d, in: household, shelf: "dependents"),
                let child = (try? JSON.decode(body)).flatMap(Dependent.read)
            else { continue }
            let mine = ownChildren.removeValue(forKey: d.id)
            try await putOwn(
                "dependents", id: mine?.id ?? HouseholdIDs.copied(shelf: "dependents", id: d.id), plaintext: body,
                createdAt: mine?.createdAt ?? d.createdAt ?? Date(timeIntervalSince1970: Double(child.atMs) / 1000),
                creates: mine == nil)
            written += 1
        }
        return written
    }

    // MARK: Leave

    func leave(hid: String, opened: HouseholdOpened?) async throws(HouseholdRefusal) {
        let current: HouseholdRecord
        do {
            guard let r = try await record(hid)?.record else { return }
            current = r
        } catch {
            throw Self.refusal(error)
        }
        if let opened, current.members.count > 1 {
            try await changeLedger(opened) { had in
                had.members.contains(uid) ? had.removing(uid) : nil
            }
        }
        try await leaveOrDissolve(current)
    }

    /// `leaveOrDissolve`: a refusal after the commit's answer was lost counts as done once the server no longer
    /// lists this member.
    private func leaveOrDissolve(_ r: HouseholdRecord) async throws(HouseholdRefusal) {
        do {
            if r.members.count <= 1 && r.members.contains(uid) {
                try await dissolve(r.hid)
            } else {
                let batch = db.batch()
                batch.deleteDocument(wrapRef(r.hid))
                batch.deleteDocument(home(r.hid).collection("summaries").document(uid))
                batch.deleteDocument(home(r.hid).collection(FoodShelf.eveningSpans.rawValue).document(uid))
                batch.updateData(["members": FieldValue.arrayRemove([uid])], forDocument: home(r.hid))
                try await batch.commit()
            }
        } catch {
            if Self.denied(error) {
                do { if try await record(r.hid)?.record.members.contains(uid) != true { return } } catch {}
            }
            throw Self.refusal(error)
        }
    }

    private func dissolve(_ hid: String) async throws {
        // The Swift-only shelves go first and alone: a missing rule leaves them for the server's sweep.
        for name in Self.swiftShelves {
            if let docs = try? await home(hid).collection(name).getDocuments(source: .server).documents {
                try? await deleteAll(docs.map(\.reference))
            }
        }
        var refs: [DocumentReference] = []
        for name in Self.frozenShelves + ["summaries"] {
            refs += try await home(hid).collection(name).getDocuments().documents.map(\.reference)
        }
        try await deleteAll(refs)
        let last = db.batch()
        last.deleteDocument(wrapRef(hid))
        last.deleteDocument(home(hid))
        try await last.commit()
    }

    private func deleteAll(_ refs: [DocumentReference]) async throws {
        for start in stride(from: 0, to: refs.count, by: Self.deleteBatch) {
            let batch = db.batch()
            for ref in refs[start..<min(start + Self.deleteBatch, refs.count)] { batch.deleteDocument(ref) }
            try await batch.commit()
        }
    }

    // MARK: The move to a fresh key

    func owedMove(in household: HouseholdOpened) async -> HouseholdOpened? {
        guard let records = try? await mine() else { return nil }
        if let from = records.first(where: { HouseholdIDs.moved(journalKey: journalKey, oldHid: $0.hid) == household.hid }),
            let opened = try? await open(from)
        {
            return opened
        }
        guard let fresh = try? await record(household.hid), fresh.record.members.count == 1, fresh.joinedWith != nil else {
            return nil
        }
        return HouseholdOpened(record: fresh.record, key: household.key)
    }

    func moveToFreshKey(from household: HouseholdOpened) async throws(HouseholdRefusal) -> HouseholdOpened {
        let hid = HouseholdIDs.moved(journalKey: journalKey, oldHid: household.hid)
        let to: HouseholdOpened
        if let there = try await mine().first(where: { $0.hid == hid }) {
            guard let opened = try await open(there) else { throw .failed }
            to = opened
        } else {
            to = try await create(hid: hid)
        }
        try? await moveOwnEveningSpans(from: household, to: to)
        for name in Self.frozenShelves + ["mealExtras"] {
            let docs: [ShelfRow]
            do {
                docs = try await shelf(household.hid, name)
            } catch where Self.swiftShelves.contains(name) {
                continue
            }
            for d in docs {
                guard var clear = open(d, in: household, shelf: name) else { continue }
                if name == HouseholdShelfName.settings.rawValue && d.id == HouseholdBroughtIn.doc {
                    let ledger = HouseholdBroughtIn.read((try? JSON.decode(clear))?.object).onlyOf(to.record.members)
                    clear = JSON.encode(.object(ledger.json))
                }
                let created: Bool
                do {
                    created = try await createIfAbsent(to, shelf: name, id: d.id, plaintext: clear, createdAt: d.createdAt ?? now())
                } catch where Self.swiftShelves.contains(name) {
                    continue
                }
                guard created, let ticks = d.ticks else { continue }
                let fromPath = SealContext.householdDocument(hid: household.hid, shelf: name, id: d.id)
                let toPath = SealContext.householdDocument(hid: to.hid, shelf: name, id: d.id)
                guard let clearTicks = try? household.key.sealer.openFile(ticks, context: SealContext.ticks(ofPath: fromPath))
                else { continue }
                let resealed = to.key.sealer.sealFile(clearTicks, context: SealContext.ticks(ofPath: toPath))
                try? await home(to.hid).collection(name).document(d.id).updateData(["ticks": resealed])
            }
        }
        try await leaveOrDissolve(household.record)
        return to
    }

    /// `eveningSpans/{uid}` is in the summaries' shape (no `rev`), and only its member may write it, so only this
    /// member's own moves; the other's is left for the server's sweep.
    private func moveOwnEveningSpans(from: HouseholdOpened, to: HouseholdOpened) async throws {
        let data = try await home(from.hid).collection("eveningSpans").document(uid).getDocument(source: .server).data()
        guard let sealed = data?["sealed"] as? Data,
            let clear = try? from.key.sealer.openFile(
                sealed, context: SealContext.householdDocument(hid: from.hid, shelf: "eveningSpans", id: uid))
        else { return }
        let target = home(to.hid).collection("eveningSpans").document(uid)
        guard try await !target.getDocument(source: .server).exists else { return }
        try await target.setData([
            "sealed": to.key.sealer.sealFile(clear, context: SealContext.householdDocument(hid: to.hid, shelf: "eveningSpans", id: uid)),
            "createdAt": data?["createdAt"] ?? FieldValue.serverTimestamp(), "updatedAt": FieldValue.serverTimestamp(),
        ])
    }

    // MARK: Reading

    private func mine() async throws(HouseholdRefusal) -> [HouseholdRecord] {
        do {
            return try await households.whereField("members", arrayContains: uid).getDocuments(source: .server).documents
                .compactMap { HouseholdRecord.read(FirestoreCoding.document($0)) }
        } catch {
            throw Self.refusal(error)
        }
    }

    /// The record with `joinedWith`, which `HouseholdRecord` does not carry; nil when it is gone or not readable.
    private func record(_ hid: String) async throws -> (record: HouseholdRecord, joinedWith: String?)? {
        let snapshot: DocumentSnapshot
        do {
            snapshot = try await home(hid).getDocument(source: .server)
        } catch where Self.denied(error) {
            return nil
        }
        guard snapshot.exists, let record = HouseholdRecord.read(FirestoreCoding.document(snapshot)) else { return nil }
        return (record, snapshot.data()?["joinedWith"] as? String)
    }

    private func open(_ record: HouseholdRecord) async throws(HouseholdRefusal) -> HouseholdOpened? {
        let wrapped: Data?
        do {
            wrapped = try await wrapRef(record.hid).getDocument().data()?["wrapped"] as? Data
        } catch {
            throw Self.refusal(error)
        }
        guard let wrapped, let key = try? HouseholdKey.unwrap(wrapped, journalKey: journalKey, hid: record.hid, uid: uid),
            key.keyID == record.keyID
        else { return nil }
        return HouseholdOpened(record: record, key: key)
    }

    struct ShelfRow {
        var id: String
        var sealed: Data
        var createdAt: Date?
        var ticks: Data?
    }

    /// `list`: a shelf from the server, none without an int `rev` and a bytes `sealed`.
    private func shelf(_ hid: String, _ name: String) async throws(HouseholdRefusal) -> [ShelfRow] {
        do {
            return try await home(hid).collection(name).getDocuments(source: .server).documents.compactMap { d in
                let data = d.data()
                guard data["rev"] is Int64 || data["rev"] is Int, let sealed = data["sealed"] as? Data else { return nil }
                return ShelfRow(
                    id: d.documentID, sealed: sealed, createdAt: (data["createdAt"] as? Timestamp)?.dateValue(),
                    ticks: data["ticks"] as? Data)
            }
        } catch {
            throw Self.refusal(error)
        }
    }

    private func open(_ row: ShelfRow, in household: HouseholdOpened, shelf name: String) -> Data? {
        try? household.key.sealer.openFile(
            row.sealed, context: SealContext.householdDocument(hid: household.hid, shelf: name, id: row.id))
    }

    private func kitchenItem(_ body: Data?) -> KitchenItem? {
        body.flatMap { try? JSON.decode($0) }?.object.flatMap(KitchenItem.read)
    }

    struct OwnDoc {
        var id: String
        var createdAt: Date
        var body: Data?
    }

    /// A personal shelf (`kitchenItems`, `dependents`) read whole from the server: a cache can be partial, and the
    /// ledger must never record a bring-in that missed something.
    private func own(_ collection: String) async throws(HouseholdRefusal) -> [OwnDoc] {
        do {
            let sealer = journalKey.sealer
            return try await db.collection(collection).whereField("ownerID", isEqualTo: uid).getDocuments(source: .server)
                .documents.map { d in
                    let data = d.data()
                    let body = (data["sealed"] as? Data).flatMap {
                        try? sealer.openFile($0, context: SealContext.document(collection, d.documentID))
                    }
                    return OwnDoc(
                        id: d.documentID, createdAt: (data["createdAt"] as? Timestamp)?.dateValue() ?? now(), body: body)
                }
        } catch {
            throw Self.refusal(error)
        }
    }

    private func isBroughtIn(_ household: HouseholdOpened) async throws(HouseholdRefusal) -> Bool {
        guard let row = try await shelf(household.hid, "settings").first(where: { $0.id == HouseholdBroughtIn.doc }) else {
            return false
        }
        let ledger = HouseholdBroughtIn.read(open(row, in: household, shelf: "settings").flatMap { try? JSON.decode($0) }?.object)
        return ledger.members.contains(uid)
    }

    // MARK: Writing

    private func wrapFields(_ wrapped: Data) -> [String: Any] {
        ["wrapped": wrapped, "createdAt": FieldValue.serverTimestamp()]
    }

    /// A shelf document created only where none is: `rev` 1, the household key's envelope at its own path.
    @discardableResult
    private func createIfAbsent(
        _ household: HouseholdOpened, shelf name: String, id: String, plaintext: Data, createdAt: Date
    ) async throws(HouseholdRefusal) -> Bool {
        let ref = home(household.hid).collection(name).document(id)
        let sealed = household.key.sealer.sealFile(
            plaintext, context: SealContext.householdDocument(hid: household.hid, shelf: name, id: id))
        do {
            let made = try await db.runTransaction { tx, errorPointer -> Any? in
                do {
                    if try tx.getDocument(ref).exists { return false }
                } catch {
                    errorPointer?.pointee = error as NSError
                    return nil
                }
                tx.setData(
                    [
                        "sealed": sealed, "rev": 1, "createdAt": Timestamp(date: createdAt),
                        "updatedAt": FieldValue.serverTimestamp(),
                    ], forDocument: ref)
                return true
            }
            return made as? Bool ?? false
        } catch {
            throw Self.refusal(error)
        }
    }

    /// `settings/broughtIn` changed under its `rev`; `change` returns nil to leave it as it is.
    private func changeLedger(
        _ household: HouseholdOpened, _ change: @escaping @Sendable (HouseholdBroughtIn) -> HouseholdBroughtIn?
    ) async throws(HouseholdRefusal) {
        let ref = home(household.hid).collection("settings").document(HouseholdBroughtIn.doc)
        let context = SealContext.householdDocument(hid: household.hid, shelf: "settings", id: HouseholdBroughtIn.doc)
        let sealer = household.key.sealer
        do {
            _ = try await db.runTransaction { tx, errorPointer -> Any? in
                let snapshot: DocumentSnapshot
                do {
                    snapshot = try tx.getDocument(ref)
                } catch {
                    errorPointer?.pointee = error as NSError
                    return nil
                }
                let data = snapshot.data()
                let had = HouseholdBroughtIn.read(
                    (data?["sealed"] as? Data).flatMap { try? sealer.openFile($0, context: context) }
                        .flatMap { try? JSON.decode($0) }?.object)
                guard let next = change(had) else { return nil }
                let sealed = sealer.sealFile(JSON.encode(.object(next.json)), context: context)
                if let rev = (data?["rev"] as? NSNumber)?.int64Value {
                    tx.updateData(["sealed": sealed, "rev": rev + 1, "updatedAt": FieldValue.serverTimestamp()], forDocument: ref)
                } else {
                    tx.setData(
                        [
                            "sealed": sealed, "rev": 1, "createdAt": Timestamp(date: Date()),
                            "updatedAt": FieldValue.serverTimestamp(),
                        ], forDocument: ref)
                }
                return nil
            }
        } catch {
            throw Self.refusal(error)
        }
    }

    /// A personal document as the frozen stores write it: created with `ownerID` and `createdAt`, else `sealed` alone.
    private func putOwn(_ collection: String, id: String, plaintext: Data, createdAt: Date, creates: Bool)
        async throws(HouseholdRefusal)
    {
        let sealed = journalKey.sealer.sealFile(plaintext, context: SealContext.document(collection, id))
        let ref = db.collection(collection).document(id)
        do {
            if creates {
                try await ref.setData(["sealed": sealed, "ownerID": uid, "createdAt": Timestamp(date: createdAt)])
            } else {
                try await ref.updateData(["sealed": sealed])
            }
        } catch {
            throw Self.refusal(error)
        }
    }

    private func commit(_ batch: WriteBatch) async throws(HouseholdRefusal) {
        do { try await batch.commit() } catch { throw Self.refusal(error) }
    }

    /// A personal plan's `createdAt`: its Monday at local midnight.
    private func midnight(_ day: DayKey) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day)) ?? now()
    }

    static func denied(_ error: Error) -> Bool {
        let e = error as NSError
        return e.domain == FirestoreErrorDomain && e.code == FirestoreErrorCode.permissionDenied.rawValue
    }

    static func refusal(_ error: Error) -> HouseholdRefusal {
        if let r = error as? HouseholdRefusal { return r }
        let e = error as NSError
        guard e.domain == FirestoreErrorDomain else { return .failed }
        switch FirestoreErrorCode.Code(rawValue: e.code) {
        case .permissionDenied: return .refused
        case .unavailable, .deadlineExceeded: return .offline
        default: return .failed
        }
    }
}
