@preconcurrency import FirebaseAuth
@preconcurrency import FirebaseFirestore
import Foundation
import Store

/// Collects the household's listens into one view and yields it on every change.
final class HouseholdListen: @unchecked Sendable {
    private let lock = NSLock()
    private var view = HouseholdView(standing: .none)
    private var heard: Set<String> = []
    private var faults: [String: Int] = [:]
    private var inner: [OpenedListen] = []
    private var generation = 0
    let yield: @Sendable (HouseholdView) -> Void

    init(yield: @escaping @Sendable (HouseholdView) -> Void) { self.yield = yield }

    /// Starts a new household's listens; earlier ones stop. Returns the generation later updates must carry.
    func begin(_ standing: HouseholdStanding, listens: Set<String>) -> Int {
        let (old, out, g) = lock.withLock { () -> ([OpenedListen], HouseholdView, Int) in
            generation += 1
            let old = inner
            inner = []
            view = HouseholdView(standing: standing)
            heard = []
            faults = [:]
            view.fromServer = listens.isEmpty
            pending = listens
            return (old, view, generation)
        }
        old.forEach { $0.stop() }
        yield(out)
        return g
    }

    private var pending: Set<String> = []

    /// Whether `standing` is the one already listened to, so a membership snapshot that changes nothing restarts nothing.
    func isCurrent(_ standing: HouseholdStanding) -> Bool { lock.withLock { generation > 0 && view.standing == standing } }

    func keep(_ r: OpenedListen, _ g: Int) {
        let stale = lock.withLock { () -> Bool in
            guard g == generation else { return true }
            inner.append(r)
            return false
        }
        if stale { r.stop() }
    }

    func update(_ g: Int, _ listen: String, fromCache: Bool, _ change: (inout HouseholdView) -> Void) {
        let out = lock.withLock { () -> HouseholdView? in
            guard g == generation else { return nil }
            change(&view)
            if !fromCache {
                heard.insert(listen)
                faults[listen] = nil
            }
            view.fromServer = heard.isSuperset(of: pending)
            view.fault = faults.values.first
            return view
        }
        if let out { yield(out) }
    }

    /// The server refused `listen`, which is being asked again; what it last said stays.
    func refused(_ g: Int, _ listen: String, _ code: Int) {
        let out = lock.withLock { () -> HouseholdView? in
            guard g == generation else { return nil }
            faults[listen] = code
            view.fault = code
            return view
        }
        if let out { yield(out) }
    }

    /// The membership listen, which outlives each home's listens: its refusal (nil: the server answered).
    func membership(_ code: Int?) {
        let out = lock.withLock { () -> HouseholdView? in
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
            defer { inner = [] }
            return inner
        }
        old.forEach { $0.stop() }
    }
}

extension FirestoreStore {
    /// The household this account is in, opened with `journalKey`'s wrap. Plans are read from `sinceWeek`'s Monday
    /// (`yyyy-MM-dd`), as the frozen app reads them from last week's.
    public nonisolated func household(journalKey: JournalKey, sinceWeek: String) -> AsyncStream<HouseholdView> {
        let uid = uid
        nonisolated(unsafe) let db = db
        nonisolated(unsafe) let auth = auth
        let streams = streams
        return AsyncStream { continuation in
            guard let id = streams.add({ continuation.finish() }) else {
                continuation.finish()
                return
            }
            let listen = HouseholdListen { continuation.yield($0) }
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
                        guard case .open(let opened) = standing else {
                            _ = listen.begin(standing, listens: [])
                            return
                        }
                        Self.listenShelves(opened, uid: uid, db: db, sinceWeek: sinceWeek, alive: alive, into: listen)
                    }
                })
            continuation.onTermination = { _ in
                outer.stop()
                listen.stop()
                streams.remove(id)
            }
        }
    }

    static func listenShelves(
        _ opened: HouseholdOpened, uid: String, db: Firestore, sinceWeek: String, alive: @escaping @Sendable () -> Bool,
        into listen: HouseholdListen
    ) {
        let home = db.collection("households").document(opened.hid)
        let g = listen.begin(.open(opened), listens: ["summaries", "plans", "food"])
        @Sendable func hear<T>(_ name: String, _ state: ReadState<T>, _ change: (inout HouseholdView, [Row<T>]) -> Void) {
            switch state {
            case .rows(let rows, let fromCache): listen.update(g, name, fromCache: fromCache) { change(&$0, rows) }
            case .failed(let code): listen.refused(g, name, code)
            }
        }
        nonisolated(unsafe) let summaries = home.collection("summaries")
        listen.keep(
            OpenedListen(
                "summaries", alive: alive, add: { summaries.listenRaw($0) },
                open: { d in d["sealed"]?.bytes.flatMap { opened.openSummary($0, uid: d.id) } },
                hear: { state in
                    hear("summaries", state) { view, rows in
                        view.summaries = Dictionary(rows.compactMap { r in r.value.map { (r.id, $0) } }) { $1 }
                        view.ownSummaryExists = rows.contains { $0.id == uid }
                    }
                }), g)
        nonisolated(unsafe) let plans = home.collection(HouseholdShelfName.mealPlans.rawValue)
            .order(by: FieldPath.documentID()).start(at: [sinceWeek])
        listen.keep(
            OpenedListen(
                "plans", alive: alive, add: { plans.listenRaw($0) },
                open: { d in
                    d["sealed"]?.bytes.flatMap { opened.open($0, shelf: .mealPlans, id: d.id) }.flatMap(MealPlan.read)
                },
                hear: { state in hear("plans", state) { $0.plans = $1.compactMap(\.value) } }), g)
        nonisolated(unsafe) let food = home.collection(HouseholdShelfName.settings.rawValue).document(HouseholdFood.doc)
        listen.keep(
            OpenedListen(
                "food", alive: alive, add: { food.listenRaw($0) },
                open: { d in
                    d["sealed"]?.bytes.flatMap { opened.open($0, shelf: .settings, id: HouseholdFood.doc) }
                        .flatMap(HouseholdFood.read)
                },
                hear: { state in hear("food", state) { $0.food = $1.first?.value } }), g)
    }

    /// This member's summary written as the frozen app writes it (`putSummary`): created with both times, else only
    /// the envelope and `updatedAt`. Queued while offline.
    public nonisolated func putHouseholdSummary(_ summary: HouseholdSummary, in opened: HouseholdOpened, exists: Bool) async throws {
        guard !streams.isClosed, auth.currentUser?.uid == uid else { throw StoreClosed() }
        let sealed = opened.sealSummary(summary, uid: uid)
        let doc = db.collection("households").document(opened.hid).collection("summaries").document(uid)
        if exists {
            try await doc.updateData(["sealed": sealed, "updatedAt": FieldValue.serverTimestamp()])
        } else {
            try await doc.setData([
                "sealed": sealed, "createdAt": FieldValue.serverTimestamp(), "updatedAt": FieldValue.serverTimestamp(),
            ])
        }
    }
}

extension FirestoreStore {
    /// The households a backup carries, read as `ServiceAccountHouseholds.stored` reads them: membership, the member's
    /// own summary and every shelf from the server; the wrap as `FirestoreHouseholdRemote.wrap` reads it. Throws when
    /// a read fails, so a backup is never made without a household it should hold.
    public nonisolated func householdBackups(journalKey: JournalKey) async throws -> [HouseholdBackup] {
        let uid = uid
        nonisolated(unsafe) let db = db
        let households = db.collection("households")
        let records = try await households.whereField("members", arrayContains: uid).getDocuments(source: .server).documents
            .compactMap { HouseholdRecord.read(FirestoreCoding.document($0)) }
        let open = try await HouseholdResolve.backedUp(records, uid: uid, journalKey: journalKey) { hid in
            try await households.document(hid).collection("keys").document(uid).getDocument().data()?["wrapped"] as? Data
        }
        var out: [HouseholdBackup] = []
        for (opened, wrapped) in open {
            let home = households.document(opened.hid)
            let summary = try await home.collection("summaries").document(uid).getDocument(source: .server)
                .data()?["sealed"] as? Data
            var shelves: [HouseholdShelfName: [StoredDocument]] = [:]
            for shelf in HouseholdShelfName.allCases {
                shelves[shelf] = try await home.collection(shelf.rawValue).getDocuments(source: .server).documents
                    .map { FirestoreCoding.document($0) }
            }
            out.append(HouseholdBackup.stored(opened, wrapped: wrapped, summary: summary, shelves: shelves))
        }
        return out
    }
}

/// Runs one resolve at a time, newest last, so a slow wrap read never lands after a newer membership.
final class ResolveQueue: @unchecked Sendable {
    private let lock = NSLock()
    private var last: Task<Void, Never>?

    func run(_ work: @escaping @Sendable () async -> Void) {
        lock.withLock {
            let before = last
            last = Task {
                await before?.value
                await work()
            }
        }
    }
}
