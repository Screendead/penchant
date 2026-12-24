@preconcurrency import FirebaseAuth
@preconcurrency import FirebaseFirestore
import Foundation
import Store
import Synchronization

// The food shelves on Firestore, written as the frozen app writes them (lib/train/kitchen/*_store.dart for a person
// alone, lib/household/household_remote.dart and household_kitchen.dart for a household). Transactions:
// firebase.google.com/docs/firestore/manage-data/transactions; listens: firebase.google.com/docs/firestore/query-data/listen.

/// Where each shelf document lives and how its envelope is bound, in one home.
struct ShelfPlace: Sendable {
    let home: ShelfHome
    let uid: String

    /// `foodSpend` is always the person's own, in a household too.
    func ownRouted(_ shelf: FoodShelf) -> Bool { !shelf.sharedIn(home) }

    static func collection(_ shelf: FoodShelf) -> StoreCollection? {
        switch shelf {
        case .kitchenItems: .kitchenItems
        case .mealPlans: .mealPlans
        case .dependents: .dependents
        case .foodSpend: .foodSpend
        case .mealExtras: .mealExtras
        case .shopping: .shoppingLists
        case .dinner, .eveningSpans: nil
        }
    }

    /// The largest plaintext bucket the household rules take for a shelf's file envelope.
    static func householdCap(_ shelf: FoodShelf) -> Int {
        switch shelf {
        case .kitchenItems, .foodSpend: 4096
        case .dependents, .dinner, .eveningSpans: 16384
        case .mealPlans, .mealExtras, .shopping: 262_144
        }
    }

    /// A household shelf that carries `rev`. A member's evenings are written only by that member, so they carry none.
    static func revChecked(_ shelf: FoodShelf) -> Bool { shelf != .eveningSpans }
}

/// The weeks a full read of plans covers (the frozen app's `cookbookWeeks`), and the one before.
let shelfYearDays = 53 * 7

/// The `FoodShelves` of one home on Firestore. A person alone writes plain sealed documents through the store's
/// outbox; a household writes each `apply` as one transaction over the stored `rev`s.
public struct FirestoreFoodShelves: FoodShelves {
    public let home: ShelfHome
    let store: FirestoreStore
    let opened: HouseholdOpened?
    nonisolated(unsafe) let db: Firestore

    init(store: FirestoreStore, home: ShelfHome, opened: HouseholdOpened?) {
        self.store = store
        self.home = home
        self.opened = opened
        db = store.db
    }

    var place: ShelfPlace { ShelfPlace(home: home, uid: store.uid) }

    // MARK: Reads

    public func read(_ shelf: FoodShelf) async throws -> [ShelfDoc] {
        let since = Calendar.gregorianHere.date(byAdding: .day, value: -shelfYearDays, to: Date()) ?? .distantPast
        if place.ownRouted(shelf) {
            guard let c = ShelfPlace.collection(shelf) else { return [] }
            var q: Query = db.collection(c.rawValue).whereField("ownerID", isEqualTo: store.uid)
            if shelf == .mealPlans {
                q = db.query(.mealPlans, store.uid)
                    .whereField("createdAt", isGreaterThanOrEqualTo: FirebaseFirestore.Timestamp(date: since))
                    .ordered(.mealPlans)
            }
            return try await found(q, on: shelf).compactMap { ShelfOpen.own(shelf, FirestoreCoding.document($0), sealer: store.sealer) }
        }
        guard let opened, let (collection, fixed) = shelf.path(in: home) else { return [] }
        let base = db.collection("households").document(opened.hid).collection(collection)
        if let fixed {
            let ref = base.document(fixed)
            var d: DocumentSnapshot?
            if store.shelvesHeard.knows(shelf) { d = try? await ref.getDocument(source: .cache) }
            if d == nil { d = try await FirestoreStore.latest(ref) }
            guard let d, d.exists else { return [] }
            return [ShelfOpen.household(shelf, FirestoreCoding.document(d), opened)].compactMap { $0 }
        }
        var q: Query = base
        if shelf == .mealPlans || shelf == .mealExtras {
            let week = Calendar.gregorianHere.mondayKey(of: since)
            q = q.order(by: FieldPath.documentID()).start(at: [week])
        }
        return try await found(q, on: shelf).compactMap { ShelfOpen.household(shelf, FirestoreCoding.document($0), opened) }
    }

    /// This phone's copy once the live view has heard `shelf`, writes still queued included; before that the server's.
    private func found(_ query: Query, on shelf: FoodShelf) async throws -> [QueryDocumentSnapshot] {
        store.shelvesHeard.knows(shelf)
            ? try await query.getDocuments(source: .cache).documents : try await FirestoreStore.latest(query)
    }

    // MARK: Writes

    public func apply(_ changes: [ShelfChange], action: String) async throws {
        guard case .household = home, let opened else {
            for change in changes { try await applyOwn(change, action: action) }
            return
        }
        let own = changes.filter { place.ownRouted($0.shelf) }
        let shared = changes.filter { !place.ownRouted($0.shelf) }
        guard shared.count <= Self.transactionDocs else { throw ShelfError.tooMany }
        if !shared.isEmpty { try await transact(shared, opened) }
        for change in own { try await applyOwn(change, action: action) }
    }

    /// A plain write through the outbox: queued offline, settled by the store.
    func applyOwn(_ change: ShelfChange, action: String) async throws {
        guard let c = ShelfPlace.collection(change.shelf) else { throw ShelfError.noShelf }
        let sealer = store.sealer
        switch change {
        case .put(_, let id, let body, _, let createdAtMs):
            let write: DocumentWrite
            if try await ownExists(change.shelf, c, id: id) {
                write = try Writes.updateRecord(c, id: id, content: body, sealer: sealer)
            } else {
                if c == .shoppingLists, id != store.uid { throw ShelfError.noShelf }
                write = try Writes.createRecord(
                    c, id: id, ownerID: store.uid, createdAt: Date(timeIntervalSince1970: Double(createdAtMs) / 1000),
                    content: body, sealer: sealer)
            }
            try await store.apply(write, action: action)
        case .delete(_, let id, _):
            guard try await ownExists(change.shelf, c, id: id) else { return }
            try await store.apply(Writes.delete(c, id: id), action: action)
        }
    }

    /// By the owner query bounded to the id, as `reconcile` asks: a `get` of a missing owned document is refused.
    /// The cache first, which holds this phone's own queued creates. Its silence is absence once the live view has
    /// heard the shelf, except for plans, of which the view hears only the recent weeks.
    func ownExists(_ shelf: FoodShelf, _ c: StoreCollection, id: String) async throws -> Bool {
        let q = db.collection(c.rawValue).whereField("ownerID", isEqualTo: store.uid)
            .order(by: FieldPath.documentID()).start(at: [id]).end(at: [id])
        if let here = try? await q.getDocuments(source: .cache).documents, !here.isEmpty { return true }
        if shelf != .mealPlans, store.shelvesHeard.knows(shelf) { return false }
        return try await !FirestoreStore.inTime(q).isEmpty
    }

    /// One transaction: every document read first, each checked against the `rev` its change was made from
    /// (`_check` in household_kitchen.dart), then written at `rev + 1`. Never queued: offline it throws `notReached`.
    func transact(_ changes: [ShelfChange], _ opened: HouseholdOpened) async throws {
        struct Step: @unchecked Sendable {
            let shelf: FoodShelf
            let ref: DocumentReference
            let sealed: Data?
            let basedOn: Int64?
            let createdAtMs: Int64
        }
        var steps: [Step] = []
        for change in changes {
            guard let (collection, fixed) = change.shelf.path(in: home) else { throw ShelfError.noShelf }
            let id = change.id
            if let fixed, fixed != id { throw ShelfError.noShelf }
            if change.shelf == .eveningSpans, id != store.uid { throw ShelfError.noShelf }
            let ref = db.collection("households").document(opened.hid).collection(collection).document(id)
            switch change {
            case .put(let shelf, _, let body, let basedOn, let createdAtMs):
                let sealed = opened.key.sealer.sealFile(
                    JSON.encode(body), context: SealContext.householdDocument(hid: opened.hid, shelf: collection, id: id))
                guard sealed.count <= ShelfPlace.householdCap(shelf) + 29 else { throw WriteRefusal.tooLarge }
                steps.append(Step(shelf: shelf, ref: ref, sealed: sealed, basedOn: basedOn, createdAtMs: createdAtMs))
            case .delete(let shelf, _, let basedOn):
                steps.append(Step(shelf: shelf, ref: ref, sealed: nil, basedOn: basedOn, createdAtMs: 0))
            }
        }
        let all = steps
        do {
            _ = try await db.runTransaction { tx, errorPointer -> Any? in
                var current: [DocumentSnapshot] = []
                do {
                    for step in all { current.append(try tx.getDocument(step.ref)) }
                } catch {
                    errorPointer?.pointee = error as NSError
                    return nil
                }
                for (step, snap) in zip(all, current) {
                    let rev = snap.exists ? (snap.data()?["rev"] as? NSNumber)?.int64Value : nil
                    if ShelfPlace.revChecked(step.shelf) {
                        if !snap.exists {
                            if step.sealed != nil, step.basedOn != nil {
                                errorPointer?.pointee = ShelfConflict.error
                                return nil
                            }
                        } else if step.basedOn == nil || rev != step.basedOn {
                            errorPointer?.pointee = ShelfConflict.error
                            return nil
                        }
                    }
                    guard let sealed = step.sealed else {
                        if snap.exists { tx.deleteDocument(step.ref) }
                        continue
                    }
                    let at = FirebaseFirestore.Timestamp(date: Date(timeIntervalSince1970: Double(step.createdAtMs) / 1000))
                    switch (snap.exists, ShelfPlace.revChecked(step.shelf)) {
                    case (false, true):
                        tx.setData(
                            ["sealed": sealed, "rev": 1, "createdAt": at, "updatedAt": FieldValue.serverTimestamp()],
                            forDocument: step.ref)
                    case (true, true):
                        tx.updateData(
                            ["sealed": sealed, "rev": (rev ?? -1) + 1, "updatedAt": FieldValue.serverTimestamp()],
                            forDocument: step.ref)
                    case (false, false):
                        tx.setData(["sealed": sealed, "createdAt": at, "updatedAt": FieldValue.serverTimestamp()], forDocument: step.ref)
                    case (true, false):
                        tx.updateData(["sealed": sealed, "updatedAt": FieldValue.serverTimestamp()], forDocument: step.ref)
                    }
                }
                return nil
            }
        } catch let error as NSError {
            let said = ShelfConflict.shelfError(error)
            if case ShelfError.conflict = said { for change in changes { store.shelvesHeard.doubt(change.shelf) } }
            throw said
        }
    }

    public func putTicks(planID: String, _ ticks: JSONObject, action: String) async throws {
        guard case .household = home, let opened else {
            try await store.apply(try Writes.planTicks(id: planID, ticks: ticks, sealer: store.sealer), action: action)
            return
        }
        let path = SealContext.householdDocument(hid: opened.hid, shelf: FoodShelf.mealPlans.rawValue, id: planID)
        let sealed = opened.key.sealer.sealFile(JSON.encode(ticks), context: SealContext.ticks(ofPath: path))
        guard sealed.count <= Writes.ticksCap + 29 else { throw WriteRefusal.tooLarge }
        // The completion form, so an offline phone queues the tick and returns at once.
        db.collection("households").document(opened.hid).collection(FoodShelf.mealPlans.rawValue).document(planID)
            .updateData(["ticks": sealed]) { _ in }
    }
}

enum ShelfConflict {
    static let domain = "penchant.shelves"
    static let error = NSError(domain: domain, code: 1)

    static func shelfError(_ e: NSError) -> Error {
        if e.domain == domain { return ShelfError.conflict }
        if e.domain == FirestoreErrorDomain {
            switch FirestoreErrorCode.Code(rawValue: e.code) {
            case .unavailable, .deadlineExceeded: return ShelfError.notReached
            case .failedPrecondition, .aborted: return ShelfError.conflict
            default: break
            }
        }
        return e
    }
}

/// A stored shelf document opened into a `ShelfDoc`; nil when it will not open or read.
enum ShelfOpen {
    static func own(_ shelf: FoodShelf, _ d: StoredDocument, sealer: Sealer) -> ShelfDoc? {
        guard let c = ShelfPlace.collection(shelf), let body = SealedRecord(c, document: d, sealer: sealer).opened else {
            return nil
        }
        var ticks: JSONObject?
        if shelf == .mealPlans, case .bytes(let t)? = d["ticks"] {
            ticks = (try? sealer.openFile(t, context: SealContext.ticks(ofPath: SealContext.document(c.rawValue, d.id))))
                .flatMap { try? JSON.decode($0) }?.object
        }
        return ShelfDoc(shelf: shelf, id: d.id, body: body, createdAtMs: millis(d["createdAt"]), ticks: ticks)
    }

    static func household(_ shelf: FoodShelf, _ d: StoredDocument, _ opened: HouseholdOpened) -> ShelfDoc? {
        guard let (collection, _) = shelf.path(in: .household(hid: opened.hid, members: [])),
            case .bytes(let sealed)? = d["sealed"]
        else { return nil }
        var rev: Int64?
        if ShelfPlace.revChecked(shelf) {
            guard case .int(let r)? = d["rev"] else { return nil }
            rev = r
        }
        let path = SealContext.householdDocument(hid: opened.hid, shelf: collection, id: d.id)
        guard let bytes = try? opened.key.sealer.openFile(sealed, context: path), let body = (try? JSON.decode(bytes))?.object
        else { return nil }
        var ticks: JSONObject?
        if shelf == .mealPlans, case .bytes(let t)? = d["ticks"] {
            ticks = (try? opened.key.sealer.openFile(t, context: SealContext.ticks(ofPath: path))).flatMap { try? JSON.decode($0) }?.object
        }
        return ShelfDoc(shelf: shelf, id: d.id, body: body, rev: rev, createdAtMs: millis(d["createdAt"]), ticks: ticks)
    }

    static func millis(_ v: StoredValue?) -> Int64? {
        guard case .timestamp(let s, let n)? = v else { return nil }
        return s * 1000 + n / 1_000_000
    }
}

extension Calendar {
    static var gregorianHere: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }

    /// `yyyy-MM-dd` of the Monday of the week holding `date`, here.
    func mondayKey(of date: Date) -> String {
        let weekday = component(.weekday, from: date)
        let monday = self.date(byAdding: .day, value: -((weekday + 5) % 7), to: date) ?? date
        let p = dateComponents([.year, .month, .day], from: monday)
        return DayKey(year: p.year ?? 0, month: p.month ?? 1, day: p.day ?? 1)?.text ?? ""
    }

    /// Local midnight of `day`.
    func midnight(_ day: DayKey) -> Date {
        date(from: DateComponents(year: day.year, month: day.month, day: day.day)) ?? .distantPast
    }
}

// MARK: Which home

extension FirestoreStore {
    /// The shelves of the home this account is in now: the household while one opens with `journalKey`, else the
    /// person's own. Throws `locked` for a household whose key will not open here, so nothing of a member is ever
    /// read from or written to their own account by mistake. Membership is what the live view last heard; before it
    /// has heard, the server's answer, or offline the cache's, as the frozen app's household provider reads it.
    public nonisolated func foodShelves(journalKey: JournalKey) async throws -> FirestoreFoodShelves {
        let uid = uid
        nonisolated(unsafe) let db = db
        let households = db.collection("households")
        let standing: HouseholdStanding
        if let heard = shelvesHeard.standing {
            standing = heard
        } else {
            let records = try await Self.latest(households.whereField("members", arrayContains: uid))
                .compactMap { HouseholdRecord.read(FirestoreCoding.document($0)) }
            standing = await HouseholdResolve.resolve(records, uid: uid, journalKey: journalKey) { hid in
                try? await Self.latest(households.document(hid).collection("keys").document(uid)).data()?["wrapped"] as? Data
            }
        }
        switch standing {
        case .none: return FirestoreFoodShelves(store: self, home: .own(uid: uid), opened: nil)
        case .locked: throw ShelfError.locked
        case .open(let o):
            return FirestoreFoodShelves(store: self, home: .household(hid: o.hid, members: o.record.members), opened: o)
        }
    }

    /// The shelves as last heard, for whichever home this account is in. Plans (and their extras) from `sinceWeek`'s
    /// Monday (`yyyy-MM-dd`); everything else whole. A household that will not open yields its home with nothing on
    /// it and never `fromServer`, so it is never shown as a person alone.
    public nonisolated func foodShelvesView(journalKey: JournalKey, sinceWeek: String) -> AsyncStream<FoodShelvesView> {
        let uid = uid
        let sealer = sealer
        nonisolated(unsafe) let db = db
        nonisolated(unsafe) let auth = auth
        let streams = streams
        let shelvesHeard = shelvesHeard
        let since = DayKey(parsing: sinceWeek).map(Calendar.gregorianHere.midnight) ?? .distantPast
        return AsyncStream { continuation in
            guard let id = streams.add({ continuation.finish() }) else {
                continuation.finish()
                return
            }
            let listen = ShelvesListen(shelvesHeard) { continuation.yield($0) }
            let resolving = ResolveQueue()
            let mine = db.collection("households").whereField("members", arrayContains: uid)
            let alive: @Sendable () -> Bool = { auth.currentUser?.uid == uid }
            let outer = OpenedListen(
                "households", alive: alive, ended: { continuation.finish() }, add: { mine.listenRaw($0) },
                open: HouseholdRecord.read,
                hear: { state in
                    guard case .rows(let rows, let fromCache) = state else {
                        if case .failed(let code) = state { listen.membership(code) }
                        return
                    }
                    if !fromCache { listen.membership(nil) }
                    guard !fromCache || !rows.isEmpty else { return }
                    let records = rows.compactMap(\.value)
                    resolving.run {
                        let standing = await HouseholdResolve.resolve(records, uid: uid, journalKey: journalKey) { hid in
                            let d = try? await db.collection("households").document(hid).collection("keys").document(uid)
                                .getDocument()
                            return d?.data()?["wrapped"] as? Data
                        }
                        guard !listen.isCurrent(standing) else { return }
                        switch standing {
                        case .none:
                            ShelvesListen.own(uid: uid, sealer: sealer, db: db, since: since, standing: standing, alive: alive, into: listen)
                        case .locked(let hid, _):
                            let members = records.first { $0.hid == hid }?.members ?? [uid]
                            _ = listen.begin(standing, home: .household(hid: hid, members: members), listens: nil)
                        case .open(let opened):
                            ShelvesListen.household(
                                opened, uid: uid, sealer: sealer, db: db, sinceWeek: sinceWeek, alive: alive, into: listen)
                        }
                    }
                })
            continuation.onTermination = { _ in
                outer.stop()
                listen.stop()
                streams.remove(id)
            }
        }
    }
}

/// What the live view has heard, for the changes made on this phone: the home the account is in, and the shelves the
/// server has answered for since. This phone's copy of those is as fresh as its connection allows, so a change reads
/// it instead of asking and shows at once whatever the signal.
final class ShelvesHeard: Sendable {
    private struct Heard {
        var view: ObjectIdentifier?
        var standing: HouseholdStanding?
        var shelves: Set<String> = []
        var reopened: ContinuousClock.Instant?
    }
    private let heard = Mutex(Heard())
    /// How long the view may take to hear what changed elsewhere while the app was away.
    private static let catchUp: Duration = .milliseconds(1500)

    var standing: HouseholdStanding? { heard.withLock { $0.standing } }

    func knows(_ shelf: FoodShelf) -> Bool {
        heard.withLock {
            $0.shelves.contains(shelf.rawValue) && ($0.reopened.map { .now - $0 > Self.catchUp } ?? true)
        }
    }

    func reopened() { heard.withLock { $0.reopened = .now } }

    func begin(_ view: ShelvesListen, _ standing: HouseholdStanding) {
        heard.withLock { $0 = Heard(view: ObjectIdentifier(view), standing: standing) }
    }

    func server(_ view: ShelvesListen, answered shelf: String) {
        heard.withLock { if $0.view == ObjectIdentifier(view) { $0.shelves.insert(shelf) } }
    }

    /// Another device's change came first and has not been heard here: the server is asked until it is.
    func doubt(_ shelf: FoodShelf) { heard.withLock { _ = $0.shelves.remove(shelf.rawValue) } }

    /// Nothing, once `view` stops, unless a newer one has begun.
    func end(_ view: ShelvesListen) { heard.withLock { if $0.view == ObjectIdentifier(view) { $0 = Heard() } } }
}

/// Collects one home's listens into one view, as `HouseholdListen` does for the household.
final class ShelvesListen: @unchecked Sendable {
    private let lock = NSLock()
    private let known: ShelvesHeard
    private var view = FoodShelvesView(home: .own(uid: ""))
    private var standing: HouseholdStanding?
    private var heard: Set<String> = []
    private var faults: [String: Int] = [:]
    private var pending: Set<String>?
    private var inner: [OpenedListen] = []
    private var generation = 0
    let yield: @Sendable (FoodShelvesView) -> Void

    init(_ known: ShelvesHeard, yield: @escaping @Sendable (FoodShelvesView) -> Void) {
        self.known = known
        self.yield = yield
    }

    func isCurrent(_ s: HouseholdStanding) -> Bool { lock.withLock { standing == s } }

    /// Starts a new home; earlier listens stop. `listens` nil: nothing is read and the view is never `fromServer`.
    func begin(_ s: HouseholdStanding, home: ShelfHome, listens: Set<String>?) -> Int {
        let (old, out, g) = lock.withLock { () -> ([OpenedListen], FoodShelvesView, Int) in
            generation += 1
            standing = s
            let old = inner
            inner = []
            heard = []
            faults = [:]
            pending = listens
            view = FoodShelvesView(home: home, docs: [:], fromServer: listens?.isEmpty ?? false)
            known.begin(self, s)
            return (old, view, generation)
        }
        old.forEach { $0.stop() }
        yield(out)
        return g
    }

    func keep(_ r: OpenedListen, _ g: Int) {
        let stale = lock.withLock { () -> Bool in
            guard g == generation else { return true }
            inner.append(r)
            return false
        }
        if stale { r.stop() }
    }

    func update(_ g: Int, _ listen: String, fromCache: Bool, _ change: (inout FoodShelvesView) -> Void) {
        let out = lock.withLock { () -> FoodShelvesView? in
            guard g == generation else { return nil }
            change(&view)
            if !fromCache {
                heard.insert(listen)
                known.server(self, answered: listen)
                faults[listen] = nil
            }
            view.fromServer = pending.map { heard.isSuperset(of: $0) } ?? false
            view.fault = faults.values.first
            return view
        }
        if let out { yield(out) }
    }

    /// The server refused `listen`, which is being asked again; what it last said stays.
    func refused(_ g: Int, _ listen: String, _ code: Int) {
        let out = lock.withLock { () -> FoodShelvesView? in
            guard g == generation else { return nil }
            faults[listen] = code
            view.fault = code
            return view
        }
        if let out { yield(out) }
    }

    /// The membership listen, which outlives each home's listens: its refusal (nil: the server answered).
    func membership(_ code: Int?) {
        let out = lock.withLock { () -> FoodShelvesView? in
            guard faults["members"] != code else { return nil }
            faults["members"] = code
            view.fault = faults.values.first
            return view
        }
        if let out { yield(out) }
    }

    func stop() {
        let old = lock.withLock { () -> [OpenedListen] in
            generation += 1
            standing = nil
            known.end(self)
            defer { inner = [] }
            return inner
        }
        old.forEach { $0.stop() }
    }

    /// A listen's documents onto one shelf of the view.
    private func listen(
        _ shelf: FoodShelf, _ g: Int, alive: @escaping @Sendable () -> Bool,
        add: @escaping @Sendable (@escaping @Sendable (RawSnapshot) -> Void) -> ListenerRegistration,
        open: @escaping @Sendable (StoredDocument) -> ShelfDoc?
    ) {
        keep(
            OpenedListen(
                shelf.rawValue, alive: alive, add: add, open: open,
                hear: { [weak self] state in
                    switch state {
                    case .rows(let rows, let fromCache):
                        self?.update(g, shelf.rawValue, fromCache: fromCache) { $0.docs[shelf] = rows.compactMap(\.value) }
                    case .failed(let code): self?.refused(g, shelf.rawValue, code)
                    }
                }), g)
    }

    /// A person alone: each own collection by `ownerID`, plans by `ownerID, createdAt` newest first (master's index).
    static func own(
        uid: String, sealer: Sealer, db: Firestore, since: Date, standing: HouseholdStanding,
        alive: @escaping @Sendable () -> Bool, into listen: ShelvesListen
    ) {
        let shelves: [FoodShelf] = [.kitchenItems, .mealPlans, .dependents, .foodSpend, .mealExtras, .shopping]
        let g = listen.begin(standing, home: .own(uid: uid), listens: Set(shelves.map(\.rawValue)))
        for shelf in shelves {
            guard let c = ShelfPlace.collection(shelf) else { continue }
            var q: Query = db.collection(c.rawValue).whereField("ownerID", isEqualTo: uid)
            if shelf == .mealPlans {
                q = db.query(.mealPlans, uid)
                    .whereField("createdAt", isGreaterThanOrEqualTo: FirebaseFirestore.Timestamp(date: since))
                    .ordered(.mealPlans)
            }
            let query = q
            listen.listen(shelf, g, alive: alive, add: { query.listenRaw($0) }) { ShelfOpen.own(shelf, $0, sealer: sealer) }
        }
    }

    /// A household: its shelves under the household key, and the member's own spend.
    static func household(
        _ opened: HouseholdOpened, uid: String, sealer: Sealer, db: Firestore, sinceWeek: String,
        alive: @escaping @Sendable () -> Bool, into listen: ShelvesListen
    ) {
        let home = ShelfHome.household(hid: opened.hid, members: opened.record.members)
        let shelves: [FoodShelf] = [.kitchenItems, .mealPlans, .dependents, .mealExtras, .shopping, .dinner, .eveningSpans]
        let g = listen.begin(.open(opened), home: home, listens: Set((shelves + [.foodSpend]).map(\.rawValue)))
        let base = db.collection("households").document(opened.hid)
        for shelf in shelves {
            guard let (collection, fixed) = shelf.path(in: home) else { continue }
            let open: @Sendable (StoredDocument) -> ShelfDoc? = { ShelfOpen.household(shelf, $0, opened) }
            if let fixed {
                let doc = base.collection(collection).document(fixed)
                listen.listen(shelf, g, alive: alive, add: { doc.listenRaw($0) }, open: open)
                continue
            }
            var q: Query = base.collection(collection)
            if shelf == .mealPlans || shelf == .mealExtras {
                q = q.order(by: FieldPath.documentID()).start(at: [sinceWeek])
            }
            let query = q
            listen.listen(shelf, g, alive: alive, add: { query.listenRaw($0) }, open: open)
        }
        let spend = db.collection(StoreCollection.foodSpend.rawValue).whereField("ownerID", isEqualTo: uid)
        listen.listen(.foodSpend, g, alive: alive, add: { spend.listenRaw($0) }) {
            ShelfOpen.own(.foodSpend, $0, sealer: sealer)
        }
    }
}
