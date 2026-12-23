import Foundation

/// An ordered query the store issues, as far as Firestore's indexes care. `StoreFirebase` builds every ordered
/// query from one of these, so `QueryShape.all` is the list `IndexCoverageTests` checks against
/// `firestore.indexes.json`: the emulators ignore composite indexes, so a missing one fails only in production.
public struct QueryShape: Hashable, Sendable {
    public let collection: StoreCollection
    /// Fields filtered with `==`, in the order their values are passed.
    public let equality: [String]
    /// The one field filtered by a range, if any; always the order field here.
    public let range: String?
    public let order: String
    public let descending: Bool

    public init(_ collection: StoreCollection, equality: [String], range: String?, order: String, descending: Bool) {
        self.collection = collection
        self.equality = equality
        self.range = range
        self.order = order
        self.descending = descending
    }

    /// Every habit, oldest first.
    public static let habits = QueryShape(.vices, equality: ["ownerID"], range: nil, order: "createdAt", descending: false)
    /// Entries in a `createdAt` range, oldest first.
    public static let entries = QueryShape(
        .activities, equality: ["ownerID"], range: "createdAt", order: "createdAt", descending: false)
    /// One page of a habit's entries, newest first.
    public static let habitPage = QueryShape(
        .activities, equality: ["viceID", "ownerID"], range: "createdAt", order: "createdAt", descending: true)

    /// The born-sealed collections read from a day on, newest first; the others are read whole by owner.
    public static let newestFirst: [StoreCollection] = [
        .urges, .moods, .trainingSessions, .meals, .coachThread, .screenDays, .checkIns, .weighIns, .dayStates,
    ]

    /// A collection's records from a day on, newest first.
    public static func since(_ c: StoreCollection) -> QueryShape {
        QueryShape(c, equality: ["ownerID"], range: "createdAt", order: "createdAt", descending: true)
    }

    /// A person's own meal plans from a day on (the food shelves).
    public static let mealPlans = since(.mealPlans)

    public static var all: [QueryShape] { [habits, entries, habitPage, mealPlans] + newestFirst.map(since) }
}
