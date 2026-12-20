import Foundation
import Testing

@testable import Store

/// A door that records what erase asked of it and can fail at one call.
actor MemoryEraseDoor: EraseDoor {
    var calls: [String] = []
    var documents: [String: Int]
    var failAt: String?
    var failure = EraseFailure.offline

    init(documents: [String: Int] = [:]) { self.documents = documents }

    func fail(at call: String?, with failure: EraseFailure = .offline) {
        failAt = call
        self.failure = failure
    }

    private func note(_ call: String) throws(EraseFailure) {
        if failAt == call { throw failure }
        calls.append(call)
    }

    func drain() throws(EraseFailure) { try note("drain") }
    func revokeApple(authorizationCode: String) throws(EraseFailure) { try note("revoke") }
    func leaveHouseholds() throws(EraseFailure) { try note("leave") }
    func deletePage(of collection: String, limit: Int) throws(EraseFailure) -> Int {
        try note("delete:\(collection)")
        let left = documents[collection] ?? 0
        let taken = min(left, limit)
        documents[collection] = left - taken
        return taken
    }
    func deleteKey() throws(EraseFailure) { try note("key") }
    func eraseAllowance() throws(EraseFailure) { try note("allowance") }
    func deleteAccount() throws(EraseFailure) { try note("account") }
    func wipeDevice(_ items: [EraseTable.DeviceItem]) throws(EraseFailure) { try note("device") }
}

final class MemoryEraseMarks: EraseMarks, @unchecked Sendable {
    private let lock = NSLock()
    private var mark: EraseMark?
    func read() -> EraseMark? { lock.withLock { mark } }
    func write(_ mark: EraseMark) { lock.withLock { self.mark = mark } }
    func clear() { lock.withLock { mark = nil } }
}

@Suite struct EraseTests {
    /// `OWNED_COLLECTIONS` in master's `functions/cleanup.js` on 2026-12-20.
    static let masters = [
        "activities", "vices", "dayNotes", "urges", "checkIns", "moods", "trainingProfiles", "trainingSessions",
        "coachState", "coachMessages", "meals", "coachPhotos", "weighIns", "kitchenItems", "mealPlans", "foodSpend",
        "dependents", "coachThread", "dayStates", "screenDays", "appState", "accountState", "shoppingLists",
        "mealExtras", "dateMarkers", "calls",
    ]

    @Test func theSweepIsTheServersList() {
        #expect(EraseTable.ownedCollections == Self.masters)
        #expect(EraseTable.pageSize("coachPhotos") == 10)
        #expect(EraseTable.pageSize("activities") == 500)
    }

    @Test func everyCollectionThisAppWritesByOwnerIsSwept() {
        for c in StoreCollection.allCases where CollectionTable.rule(c).ownedByField {
            #expect(EraseTable.ownedCollections.contains(c.rawValue), "\(c.rawValue) is written and never erased")
        }
        #expect(!EraseTable.ownedCollections.contains("keys"))
    }

    @Test func theOrderIsRevokeLeaveCollectionsKeyAllowanceAccountDevice() async {
        let door = MemoryEraseDoor(documents: ["activities": 1200, "coachPhotos": 25])
        let marks = MemoryEraseMarks()
        let outcome = await EraseRun(uid: "u", door: door, marks: marks).run(appleCode: "code")
        #expect(outcome == .finished)
        #expect(marks.read() == nil)
        let calls = await door.calls
        #expect(calls.prefix(3) == ["drain", "revoke", "leave"])
        #expect(calls.suffix(4) == ["key", "allowance", "account", "device"])
        #expect(calls.filter { $0 == "delete:activities" }.count == 4)
        #expect(calls.filter { $0 == "delete:coachPhotos" }.count == 4)
        #expect(calls.filter { $0.hasPrefix("delete:") }.map { String($0.dropFirst(7)) }.reduce(into: [String]()) { if $0.last != $1 { $0.append($1) } } == Self.masters)
    }

    @Test func offlineStopsBeforeAnythingIsRemoved() async {
        let door = MemoryEraseDoor()
        await door.fail(at: "drain")
        let marks = MemoryEraseMarks()
        let outcome = await EraseRun(uid: "u", door: door, marks: marks).run(appleCode: nil)
        #expect(outcome == .stopped(.offline, removing: false))
        #expect(marks.read() == nil)
        #expect(await door.calls.isEmpty)
    }

    @Test func aRefusedRevokeLeavesTheAccountWhole() async {
        let door = MemoryEraseDoor()
        await door.fail(at: "revoke", with: .failed)
        let marks = MemoryEraseMarks()
        #expect(await EraseRun(uid: "u", door: door, marks: marks).run(appleCode: "code") == .stopped(.failed, removing: false))
        #expect(marks.read() == nil)
    }

    @Test func aStoppedRunResumesWhereItStoppedAndNeverRevokesTwice() async {
        let door = MemoryEraseDoor(documents: ["vices": 3])
        await door.fail(at: "delete:dayNotes")
        let marks = MemoryEraseMarks()
        let run = EraseRun(uid: "u", door: door, marks: marks)
        #expect(await run.run(appleCode: "code") == .stopped(.offline, removing: true))
        #expect(marks.read() == EraseMark(uid: "u", next: .collections, collection: 2))
        #expect(run.resuming)
        await door.fail(at: nil)
        #expect(await run.run(appleCode: nil) == .finished)
        let calls = await door.calls
        #expect(calls.filter { $0 == "revoke" || $0 == "drain" || $0 == "leave" } == ["drain", "revoke", "leave"])
        #expect(calls.last == "device")
    }

    @Test func anOldSignInStopsAtTheAccountUntilProvedAgain() async {
        let door = MemoryEraseDoor()
        await door.fail(at: "account", with: .needsProof)
        let marks = MemoryEraseMarks()
        let run = EraseRun(uid: "u", door: door, marks: marks)
        #expect(await run.run(appleCode: nil) == .stopped(.needsProof, removing: true))
        #expect(marks.read()?.next == .account)
        await door.fail(at: nil)
        #expect(await run.run(appleCode: "second") == .finished)
        #expect(await door.calls.suffix(3) == ["revoke", "account", "device"])
    }

    @Test func aMarkAtDeviceIsFinishedWithNobodySignedIn() async {
        let door = MemoryEraseDoor()
        let marks = MemoryEraseMarks()
        marks.write(EraseMark(uid: "gone", next: .device, collection: 24))
        #expect(await EraseRun.finishWipe(door: door, marks: marks))
        #expect(marks.read() == nil)
        marks.write(EraseMark(uid: "u", next: .key, collection: 24))
        #expect(await EraseRun.finishWipe(door: door, marks: marks) == false)
        #expect(marks.read()?.next == .key)
    }

    @Test func aKillAfterTheServerDeletedTheUserIsFinishedAtTheNextLaunch() async {
        let door = MemoryEraseDoor()
        let marks = MemoryEraseMarks()
        marks.write(EraseMark(uid: "gone", next: .account, collection: 24))
        #expect(await EraseRun.finishWipe(door: door, marks: marks))
        #expect(marks.read() == nil)
        #expect(await door.calls == ["device"])
    }

    @Test func theMarkHoldsAUidAndAStepOnly() throws {
        let mark = EraseMark(uid: "u", next: .allowance, collection: 24)
        #expect(mark.json.object?.keys.sorted() == ["collection", "next", "uid", "v"])
        #expect(EraseMark(mark.json) == mark)
        let url = FileManager.default.temporaryDirectory.appending(path: "erase-\(UUID().uuidString)/mark.json")
        let file = FileEraseMarks(url: url)
        try file.write(mark)
        #expect(file.read() == mark)
        file.clear()
        #expect(file.read() == nil)
    }

    @Test func signOutKeepsTheKeychainItemAndTheLockSetting() {
        #expect(EraseTable.DeviceItem.allCases.filter { !$0.removedBySignOut } == [.settings, .appLockSetting, .keychainItem])
    }
}
