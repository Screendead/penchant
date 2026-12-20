@preconcurrency import FirebaseFirestore
import Foundation
import Store

/// The export's reads, every one from the server (`Source.server` fails offline instead of answering from the cache,
/// which holds only what screens loaded: firebase.google.com/docs/firestore/query-data/get-data), paged by document
/// id with a cursor (firebase.google.com/docs/firestore/query-data/query-cursors), opened with the journal key.
public struct FirestoreExport: ExportReading, @unchecked Sendable {
    let db: Firestore
    let uid: String
    let sealer: Sealer
    let journalKey: JournalKey

    public init(db: Firestore, uid: String, sealer: Sealer, journalKey: JournalKey) {
        self.db = db
        self.uid = uid
        self.sealer = sealer
        self.journalKey = journalKey
    }

    func owned(_ collection: String) -> Query { db.collection(collection).whereField("ownerID", isEqualTo: uid) }

    public func count(_ collection: String) async throws(ExportFailure) -> Int {
        do {
            let snapshot = try await owned(collection).count.getAggregation(source: .server)
            return snapshot.count.intValue
        } catch {
            // With the network off the SDK fails a count as invalid-argument ("Failed to get result from server"),
            // not unavailable; the query itself is always valid.
            let e = error as NSError
            if e.domain == FirestoreErrorDomain, e.code == FirestoreErrorCode.invalidArgument.rawValue { throw .offline }
            throw Self.failure(error)
        }
    }

    public func page(of collection: String, after cursor: String?, limit: Int) async throws(ExportFailure) -> [ExportDocument] {
        var query = owned(collection).order(by: FieldPath.documentID()).limit(to: limit)
        if let cursor { query = query.start(after: [cursor]) }
        do {
            let snapshot = try await query.getDocuments(source: .server)
            return snapshot.documents.map { ExportOpen.open(collection, FirestoreCoding.document($0), sealer: sealer) }
        } catch {
            throw Self.failure(error)
        }
    }

    public func household() async throws(ExportFailure) -> ExportHousehold? {
        do {
            return try await readHousehold()
        } catch let failure as ExportFailure {
            throw failure
        } catch {
            throw Self.failure(error)
        }
    }

    func readHousehold() async throws -> ExportHousehold? {
        let households = db.collection("households")
        let records = try await households.whereField("members", arrayContains: uid).getDocuments(source: .server).documents
            .compactMap { HouseholdRecord.read(FirestoreCoding.document($0)) }
        let uid = uid
        let open = try await HouseholdResolve.backedUp(records, uid: uid, journalKey: journalKey) { hid in
            try await households.document(hid).collection("keys").document(uid).getDocument(source: .server)
                .data()?["wrapped"] as? Data
        }
        guard let opened = open.first?.opened else { return nil }
        let home = households.document(opened.hid)
        var out = ExportHousehold()
        func shelf(_ name: String) async throws -> [(id: String, value: JSONValue)] {
            let docs = try await home.collection(name).getDocuments(source: .server).documents
            return docs.compactMap { d in
                guard let sealed = d.data()["sealed"] as? Data else { return nil }
                let context = SealContext.householdDocument(hid: opened.hid, shelf: name, id: d.documentID)
                guard let bytes = try? opened.key.sealer.openFile(sealed, context: context), let value = try? JSON.decode(bytes)
                else { return nil }
                return (d.documentID, value)
            }
        }
        out.kitchen = try await shelf(HouseholdShelfName.kitchenItems.rawValue).compactMap { e in
            e.value.object.flatMap(KitchenItem.read).map { (e.id, $0) }
        }
        out.plans = try await shelf(HouseholdShelfName.mealPlans.rawValue).compactMap { e in MealPlan.read(e.value).map { (e.id, $0) } }
        out.children = try await shelf(HouseholdShelfName.dependents.rawValue).map(\.value)
        out.batches = try await shelf(HouseholdShelfName.batches.rawValue).map(\.value)
        out.settings = try await shelf(HouseholdShelfName.settings.rawValue)
        out.mealExtras = try await shelf(FoodShelf.mealExtras.rawValue)
        let summary = try await home.collection("summaries").document(uid).getDocument(source: .server)
        if let sealed = summary.data()?["sealed"] as? Data,
            let bytes = try? opened.key.sealer.openFile(sealed, context: SealContext.householdSummary(hid: opened.hid, uid: uid))
        {
            out.summary = try? JSON.decode(bytes)
        }
        return out
    }

    static func failure(_ error: Error) -> ExportFailure {
        let code = (error as NSError).domain == FirestoreErrorDomain ? FirestoreErrorCode.Code(rawValue: (error as NSError).code) : nil
        return code == .unavailable || code == .deadlineExceeded ? .offline : .failed
    }
}
