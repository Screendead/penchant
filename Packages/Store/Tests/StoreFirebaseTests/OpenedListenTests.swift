@preconcurrency import FirebaseFirestore
import Foundation
import Store
import Testing

@testable import StoreFirebase

// The one way the store listens, against a server the test speaks for.

private final class FakeRegistration: NSObject, ListenerRegistration {
    func remove() {}
}

/// Every listener added so far, each with the way to answer it.
private final class FakeServer: @unchecked Sendable {
    private let lock = NSLock()
    private var listeners: [@Sendable (RawSnapshot) -> Void] = []

    var added: Int { lock.withLock { listeners.count } }

    func add(_ hear: @escaping @Sendable (RawSnapshot) -> Void) -> ListenerRegistration {
        lock.withLock { listeners.append(hear) }
        return FakeRegistration()
    }

    func say(_ snapshot: RawSnapshot) { lock.withLock { listeners.last }?(snapshot) }
}

private final class Tally: @unchecked Sendable {
    private let lock = NSLock()
    private var n = 0
    func add() { lock.withLock { n += 1 } }
    var count: Int { lock.withLock { n } }
}

private func doc(_ id: String, _ text: String, pending: Bool = false) -> RawDoc {
    RawDoc(stored: StoredDocument(id: id, data: [("sealed", .bytes(Data(text.utf8)))]), pending: pending)
}

private func until(_ done: @Sendable () -> Bool) async {
    for _ in 0..<500 where !done() { try? await Task.sleep(for: .milliseconds(5)) }
}

@Test func aRefusedListenIsToldAskedAgainAndRecovers() async {
    let server = FakeServer()
    let (states, sink) = AsyncStream<ReadState<String>>.makeStream()
    let listen = OpenedListen(
        "test", alive: { true }, retry: RetryingListener(delay: { _ in 0.01 }), add: server.add, open: { $0.id },
        hear: { sink.yield($0) })
    defer { listen.stop() }
    var heard = states.makeAsyncIterator()

    for refusal in 1...3 {
        await until { server.added == refusal }
        server.say(.failed(9))
        guard case .failed(code: 9)? = await heard.next() else {
            Issue.record("the refusal was not told")
            return
        }
    }
    await until { server.added == 4 }
    server.say(.rows({ [doc("a", "x")] }, fromCache: false))
    guard case .rows(let rows, fromCache: false)? = await heard.next() else {
        Issue.record("the answer was not told")
        return
    }
    #expect(rows.map(\.value) == ["a"])
}

@Test func theWaitGrowsToAMinute() {
    #expect([1, 2, 3, 6, 7, 20].map(RetryingListener.wait) == [1, 2, 4, 32, 60, 60])
}

@Test func aSnapshotThatOnlySettlesAWriteOpensNothing() async {
    let server = FakeServer()
    let opened = Tally(), told = Tally()
    let listen = OpenedListen(
        "test", alive: { true }, add: server.add,
        open: { d -> String in
            opened.add()
            return d.id
        }, hear: { (_: ReadState<String>) in told.add() })
    defer { listen.stop() }
    server.say(.rows({ [doc("a", "x", pending: true), doc("b", "y")] }, fromCache: true))
    server.say(.rows({ [doc("a", "x"), doc("b", "y")] }, fromCache: false))
    await until { told.count == 2 }
    #expect(opened.count == 2)
    server.say(.rows({ [doc("a", "changed"), doc("b", "y")] }, fromCache: false))
    await until { told.count == 3 }
    #expect(opened.count == 3)
}

@Test func aRefusedHouseholdOrShelfCarriesItsFaultUntilTheServerAnswers() {
    let views = Log<HouseholdView>()
    let household = HouseholdListen { views.add($0) }
    let g = household.begin(.none, listens: ["plans"])
    household.update(g, "plans", fromCache: false) { $0.ownSummaryExists = true }
    household.refused(g, "plans", 7)
    #expect(views.last?.fault == 7)
    #expect(views.last?.ownSummaryExists == true, "what was last heard stays")
    household.update(g, "plans", fromCache: true) { _ in }
    #expect(views.last?.fault == 7, "a cached answer is not the server's")
    household.update(g, "plans", fromCache: false) { _ in }
    #expect(views.last?.fault == nil)

    let shelves = Log<FoodShelvesView>()
    let listen = ShelvesListen(ShelvesHeard()) { shelves.add($0) }
    listen.membership(7)
    #expect(shelves.last?.fault == 7)
    listen.membership(nil)
    #expect(shelves.last?.fault == nil)
}

@Test func aShelfIsReadHereOnlyWhileTheLiveViewIsKnownToBeCurrent() {
    let heard = ShelvesHeard()
    let view = ShelvesListen(heard) { _ in }
    let g = view.begin(HouseholdStanding.none, home: .own(uid: "u"), listens: [FoodShelf.shopping.rawValue])
    let hears = { (fromCache: Bool) in view.update(g, FoodShelf.shopping.rawValue, fromCache: fromCache) { _ in } }
    hears(true)
    #expect(!heard.knows(.shopping), "a cached answer is not the server's")
    hears(false)
    #expect(heard.knows(.shopping))
    heard.doubt(.shopping)
    #expect(!heard.knows(.shopping), "another device came first")
    hears(false)
    #expect(heard.knows(.shopping))
    heard.reopened()
    #expect(!heard.knows(.shopping), "the app has just come back")
    #expect(heard.standing == HouseholdStanding.none)
    view.stop()
    #expect(heard.standing == nil)
}

private final class Log<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var all: [T] = []
    func add(_ value: T) { lock.withLock { all.append(value) } }
    var last: T? { lock.withLock { all.last } }
}
