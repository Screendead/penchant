import Foundation

// The kitchen, the meal plans, the children and what hangs off them, wherever they live: the person's own
// collections under their journal key, or a household's shelves under the household key. Screens and actions read
// and write through `FoodShelves` and never ask which.

/// Where a person's food shelves live.
public enum ShelfHome: Equatable, Sendable {
    case own(uid: String)
    case household(hid: String, members: [String])

    public var shared: Bool { if case .household = self { true } else { false } }
}

/// One kind of shelf document. `path` says where each lives; a shelf with no path in a home is not kept there.
public enum FoodShelf: String, CaseIterable, Sendable {
    /// The frozen app's shapes, exactly: `kitchenItems`, `mealPlans`, `dependents` (own or household), `foodSpend`
    /// (always the person's own).
    case kitchenItems, mealPlans, dependents, foodSpend
    /// One document per plan, with the plan's id: what the Swift app knows about a plan's meals that the frozen
    /// app's meal shape refuses (`MealExtras`).
    case mealExtras
    /// Shopping lines added by hand: `shoppingLists/{uid}`, or the household's `settings/shopping`.
    case shopping
    /// The household's `settings/dinner`. A person alone keeps the dinner time in their app state instead.
    case dinner
    /// `households/{hid}/eveningSpans/{uid}`: a member's own busy evenings. Households only.
    case eveningSpans

    /// The collection under the root (own) or under `households/{hid}`, and the one fixed id where the shelf is a
    /// single document. Nil where the shelf is not kept in that home. `foodSpend` is the member's own collection in
    /// a household too (`sharedIn`).
    public func path(in home: ShelfHome) -> (collection: String, fixedID: String?)? {
        switch (self, home) {
        case (.kitchenItems, _), (.mealPlans, _), (.dependents, _), (.mealExtras, _): (rawValue, nil)
        case (.foodSpend, _): (rawValue, nil)
        case (.shopping, .own(let uid)): ("shoppingLists", uid)
        case (.shopping, .household): ("settings", "shopping")
        case (.dinner, .household): ("settings", "dinner")
        case (.dinner, .own): nil
        case (.eveningSpans, .household): (rawValue, nil)
        case (.eveningSpans, .own): nil
        }
    }

    /// Kept under the household's key and rev-checked in its transaction; `foodSpend` stays in the member's own account.
    public func sharedIn(_ home: ShelfHome) -> Bool { home.shared && self != .foodSpend }

    /// Written by the frozen app too, so every key it does not know is kept and none is added (level 1).
    public var frozenShape: Bool {
        switch self {
        case .kitchenItems, .mealPlans, .dependents, .foodSpend: true
        case .mealExtras, .shopping, .dinner, .eveningSpans: false
        }
    }
}

/// A shelf document, opened.
public struct ShelfDoc: Equatable, Sendable, Identifiable {
    public var shelf: FoodShelf
    public var id: String
    public var body: JSONObject
    /// A household document's `rev`; nil for a person's own.
    public var rev: Int64?
    public var createdAtMs: Int64?
    /// A meal plan's `ticks` field, opened; nil on every other shelf and on a plan with none.
    public var ticks: JSONObject?

    public init(shelf: FoodShelf, id: String, body: JSONObject, rev: Int64? = nil, createdAtMs: Int64? = nil, ticks: JSONObject? = nil) {
        self.shelf = shelf
        self.id = id
        self.body = body
        self.rev = rev
        self.createdAtMs = createdAtMs
        self.ticks = ticks
    }
}

public enum ShelfChange: Equatable, Sendable {
    /// Create or rewrite. `basedOn` is the `rev` the body was read at (nil: the document must not exist); a person's
    /// own shelves ignore it. `createdAtMs` is used only on create.
    case put(FoodShelf, id: String, body: JSONObject, basedOn: Int64?, createdAtMs: Int64)
    case delete(FoodShelf, id: String, basedOn: Int64?)
}

extension ShelfChange {
    public var shelf: FoodShelf {
        switch self {
        case .put(let s, _, _, _, _), .delete(let s, _, _): s
        }
    }

    public var id: String {
        switch self {
        case .put(_, let id, _, _, _), .delete(_, let id, _): id
        }
    }
}

public enum ShelfError: Error, Equatable, Sendable {
    /// A household change needs the server and it was not reached; nothing was written or queued.
    case notReached
    /// The document moved since it was read: read again and re-apply.
    case conflict
    /// The household's key does not open on this phone.
    case locked
    /// More documents than one household transaction holds (`FoodShelves.transactionDocs`).
    case tooMany
    /// This shelf is not kept in this home (`FoodShelf.path`).
    case noShelf
    case unavailable
}

/// The one way to read or change the shelves from an action. In a household every `apply` is one transaction that
/// writes `rev + 1` on each document and is never queued: offline it throws `notReached`. A person's own shelves
/// take plain writes through the outbox. `putTicks` is a field-only update in both, queued offline, and never
/// touches `sealed` or `rev`.
public protocol FoodShelves: Sendable {
    var home: ShelfHome { get }
    func read(_ shelf: FoodShelf) async throws -> [ShelfDoc]
    func apply(_ changes: [ShelfChange], action: String) async throws
    func putTicks(planID: String, _ ticks: JSONObject, action: String) async throws
}

extension FoodShelves {
    /// A household transaction's document cap (`householdTransactionDocs` on master).
    public static var transactionDocs: Int { 16 }

    public func doc(_ shelf: FoodShelf, id: String) async throws -> ShelfDoc? { try await read(shelf).first { $0.id == id } }
}

/// Everything on the shelves as a screen sees it, as last heard.
public struct FoodShelvesView: Equatable, Sendable {
    public var home: ShelfHome
    public var docs: [FoodShelf: [ShelfDoc]]
    /// Every listen behind this view has heard from the server, so an absence is real.
    public var fromServer: Bool
    /// The server is refusing one of those listens with this code; it is being asked again and what it last said stays.
    public var fault: Int?

    public init(home: ShelfHome, docs: [FoodShelf: [ShelfDoc]] = [:], fromServer: Bool = false) {
        self.home = home
        self.docs = docs
        self.fromServer = fromServer
    }

    public subscript(_ shelf: FoodShelf) -> [ShelfDoc] { docs[shelf] ?? [] }
}

/// Shelves held in memory: previews, renders and tests. `reached` false makes a household's `apply` throw
/// `notReached`, as offline.
public actor MemoryFoodShelves: FoodShelves {
    public nonisolated let home: ShelfHome
    private var docs: [FoodShelf: [ShelfDoc]]
    private var reached = true
    private var sinks: [UUID: AsyncStream<FoodShelvesView>.Continuation] = [:]

    public init(home: ShelfHome, docs: [ShelfDoc] = []) {
        self.home = home
        self.docs = Dictionary(grouping: docs, by: \.shelf)
    }

    public func setReached(_ on: Bool) { reached = on }

    public func read(_ shelf: FoodShelf) -> [ShelfDoc] { docs[shelf] ?? [] }

    public func apply(_ changes: [ShelfChange], action: String) throws {
        let shared = changes.filter { $0.shelf.sharedIn(home) }
        if !shared.isEmpty {
            guard reached else { throw ShelfError.notReached }
            guard shared.count <= Self.transactionDocs else { throw ShelfError.tooMany }
        }
        var next = docs
        for change in changes {
            let checked = change.shelf.sharedIn(home)
            switch change {
            case .put(let shelf, let id, let body, let basedOn, let createdAtMs):
                guard shelf.path(in: home) != nil else { throw ShelfError.noShelf }
                var list = next[shelf] ?? []
                if let i = list.firstIndex(where: { $0.id == id }) {
                    if checked {
                        guard list[i].rev == basedOn else { throw ShelfError.conflict }
                        list[i].rev = (basedOn ?? 0) + 1
                    }
                    list[i].body = body
                } else {
                    if checked, basedOn != nil { throw ShelfError.conflict }
                    list.append(ShelfDoc(shelf: shelf, id: id, body: body, rev: checked ? 1 : nil, createdAtMs: createdAtMs))
                }
                next[shelf] = list
            case .delete(let shelf, let id, let basedOn):
                var list = next[shelf] ?? []
                guard let i = list.firstIndex(where: { $0.id == id }) else { continue }
                if checked, list[i].rev != basedOn { throw ShelfError.conflict }
                list.remove(at: i)
                next[shelf] = list
            }
        }
        docs = next
        publish()
    }

    public func putTicks(planID: String, _ ticks: JSONObject, action: String) throws {
        guard let i = docs[.mealPlans]?.firstIndex(where: { $0.id == planID }) else { throw ShelfError.conflict }
        docs[.mealPlans]?[i].ticks = ticks
        publish()
    }

    public var view: FoodShelvesView { FoodShelvesView(home: home, docs: docs, fromServer: true) }

    public nonisolated func views() -> AsyncStream<FoodShelvesView> {
        AsyncStream { continuation in
            let id = UUID()
            Task { await self.watch(id, continuation) }
            continuation.onTermination = { _ in Task { await self.unwatch(id) } }
        }
    }

    private func watch(_ id: UUID, _ sink: AsyncStream<FoodShelvesView>.Continuation) {
        sinks[id] = sink
        sink.yield(view)
    }

    private func unwatch(_ id: UUID) { sinks[id] = nil }

    private func publish() { for sink in sinks.values { sink.yield(view) } }
}
