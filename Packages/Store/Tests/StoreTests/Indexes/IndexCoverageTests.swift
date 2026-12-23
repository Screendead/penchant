import Foundation
import Testing

@testable import Store

/// Every ordered query the store issues (`QueryShape.all`) against the composite indexes production has. The emulators
/// ignore composite indexes, so a query whose index is missing passes every other test and fails on the phone with
/// failed-precondition (9), which once read as being offline.
///
/// Indexes reach production only from `master` (CI's `deploy-firestore.yml`), and the `rebuild` branch's copy of
/// `firestore.indexes.json` lags it. CI names `master`'s file as it is now in `MASTER_INDEXES`; elsewhere this reads
/// `firestore.indexes.master.json` beside this file, refreshed with
/// `git show origin/master:firestore.indexes.json > Packages/Store/Tests/StoreTests/Indexes/firestore.indexes.master.json`.
/// The matching rule follows master's `test/firestore_index_coverage.dart` and
/// firebase.google.com/docs/firestore/query-data/index-overview: equality fields in any order, then the order
/// fields with their exact direction; equality filters alone, or one order with no equality, need no composite.
@Suite struct IndexCoverageTests {
    static let here = URL(fileURLWithPath: #filePath).deletingLastPathComponent()

    static func indexes() throws -> [Index] {
        let live = ProcessInfo.processInfo.environment["MASTER_INDEXES"].map { URL(fileURLWithPath: $0) }
        let data = try Data(contentsOf: live ?? here.appendingPathComponent("firestore.indexes.master.json"))
        let root = try #require(try JSON.decode(data).object)
        return try #require(root["indexes"]?.array).compactMap { Index($0) }
    }

    @Test func everyShapeHasItsIndex() throws {
        let indexes = try Self.indexes()
        for shape in QueryShape.all {
            #expect(Self.covered(shape, by: indexes), "no index for \(shape)")
        }
    }

    @Test func anOldestFirstReadFailsWithoutItsAscendingIndex() throws {
        let without = try Self.indexes().filter { index in
            !(["activities", "vices"].contains(index.collection)
                && index.fields.last.map { $0.path == "createdAt" && !$0.descending } == true)
        }
        #expect(!Self.covered(.entries, by: without))
        #expect(!Self.covered(.habits, by: without))
        #expect(Self.covered(.habitPage, by: without))
    }

    /// The code that reaches Firestore builds every ordered query from a shape, so the list above is the whole list.
    @Test func everyOrderedQueryComesFromAShape() throws {
        let root = (0..<5).reduce(Self.here) { url, _ in url.deletingLastPathComponent() }
        let files = try ["Packages/Store/Sources/StoreFirebase", "App/Live"].flatMap {
            try FileManager.default.contentsOfDirectory(at: root.appendingPathComponent($0), includingPropertiesForKeys: nil)
        }.filter { $0.pathExtension == "swift" }
        #expect(!files.isEmpty)
        let known = ["habits", "entries", "habitPage", "mealPlans", "since"]
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            #expect(!text.contains("order(by: \""), "\(file.lastPathComponent) orders by a field outside a QueryShape")
            for match in text.matches(of: /ordered\(\.(\w+)/) {
                #expect(known.contains(String(match.1)), "\(file.lastPathComponent): \(match.1) is not in QueryShape.all")
            }
        }
    }

    static func covered(_ shape: QueryShape, by indexes: [Index]) -> Bool {
        let orders = [Field(path: shape.order, descending: shape.descending)]
        if shape.equality.isEmpty && orders.count <= 1 { return true }
        let equality = Set(shape.equality)
        return indexes.contains { index in
            guard index.collection == shape.collection.rawValue, index.fields.count == equality.count + orders.count
            else { return false }
            let prefix = index.fields.prefix(equality.count)
            return Set(prefix.map(\.path)) == equality && Array(index.fields.dropFirst(equality.count)) == orders
        }
    }

    struct Field: Equatable {
        let path: String
        let descending: Bool
    }

    struct Index {
        let collection: String
        let fields: [Field]

        init?(_ value: JSONValue) {
            guard let o = value.object, let c = o["collectionGroup"]?.string,
                (o["queryScope"]?.string ?? "COLLECTION") == "COLLECTION", let fs = o["fields"]?.array
            else { return nil }
            var fields = fs.compactMap { f -> Field? in
                guard let f = f.object, let path = f["fieldPath"]?.string, let order = f["order"]?.string else { return nil }
                return Field(path: path, descending: order == "DESCENDING")
            }
            // A trailing `__name__` in the direction of the field before it is implicit.
            if fields.count > 1, fields.last?.path == "__name__", fields.last?.descending == fields[fields.count - 2].descending {
                fields.removeLast()
            }
            collection = c
            self.fields = fields
        }
    }
}
