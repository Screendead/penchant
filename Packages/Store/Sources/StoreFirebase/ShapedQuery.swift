@preconcurrency import FirebaseFirestore
import Store

extension Firestore {
    /// `shape`'s collection filtered by its equality fields, one value each in order. The caller adds the range and
    /// then `ordered(shape)`.
    func query(_ shape: QueryShape, _ values: String...) -> Query {
        precondition(values.count == shape.equality.count)
        var q: Query = collection(shape.collection.rawValue)
        for (field, value) in zip(shape.equality, values) { q = q.whereField(field, isEqualTo: value) }
        return q
    }
}

extension Query {
    func ordered(_ shape: QueryShape) -> Query { order(by: shape.order, descending: shape.descending) }
}
