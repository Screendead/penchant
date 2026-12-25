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

    /// Another phone's documents, landing as `call` is made: once, or every time.
    private var landing: (count: Int, collection: String, call: String, always: Bool)?
    func write(_ count: Int, to collection: String, when call: String, always: Bool = false) {
        landing = (count, collection, call, always)
    }

    private func note(_ call: String) throws(EraseFailure) {
        if failAt == call { throw failure }
        calls.append(call)
        if let landing, landing.call == call {
            documents[landing.collection, default: 0] += landing.count
            if !landing.always { self.landing = nil }
        }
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
    /// Documents the server holds and this phone's copy hides until a fresh start.
    var hidden: [String: Int] = [:]
    func hide(_ count: Int, in collection: String) { hidden[collection] = count }
    func countLeft(in collection: String) throws(EraseFailure) -> Int { (documents[collection] ?? 0) + (hidden[collection] ?? 0) }
    func startFresh() throws(EraseFailure) {
        try note("fresh")
        documents.merge(hidden) { $0 + $1 }
        hidden = [:]
    }
    func deleteKey() throws(EraseFailure) { try note("key") }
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

    @Test func theOrderIsRevokeLeaveCollectionsKeyLastLookAccountDevice() async {
        let door = MemoryEraseDoor(documents: ["activities": 1200, "coachPhotos": 25])
        let marks = MemoryEraseMarks()
        let outcome = await EraseRun(uid: "u", door: door, marks: marks).run(appleCode: "code")
        #expect(outcome == .finished)
        #expect(marks.read() == nil)
        let calls = await door.calls
        #expect(calls.prefix(3) == ["drain", "revoke", "leave"])
        let swept = calls.filter { $0.hasPrefix("delete:") }.map { String($0.dropFirst(7)) }
        #expect(swept.filter { $0 == "activities" }.count == 5)
        #expect(swept.reduce(into: [String]()) { if $0.last != $1 { $0.append($1) } } == Self.masters + Self.masters)
        #expect(Array(calls.suffix(Self.masters.count + 4)) == ["leave"] + Self.masters.map { "delete:\($0)" } + ["key", "account", "device"])
    }

    @Test func whatAnotherPhoneWroteAfterItsCollectionWasSweptIsFoundBeforeTheAccountGoes() async {
        let door = MemoryEraseDoor()
        await door.write(3, to: "activities", when: "key")
        let marks = MemoryEraseMarks()
        #expect(await EraseRun(uid: "u", door: door, marks: marks).run(appleCode: nil) == .finished)
        #expect(await door.documents["activities"] == 0)
    }

    @Test func whatThisPhonesCopyHidesIsCountedByTheServerAndDeleted() async {
        let door = MemoryEraseDoor()
        await door.hide(1, in: "accountState")
        let marks = MemoryEraseMarks()
        #expect(await EraseRun(uid: "u", door: door, marks: marks).run(appleCode: nil) == .finished)
        #expect(await door.documents["accountState"] == 0)
        #expect(await door.hidden.isEmpty)
        #expect(await door.calls.filter { $0 == "fresh" }.count == 1)
    }

    @Test func aPhoneThatNeverStopsWritingLeavesTheAccountThereAndSaysSo() async {
        let door = MemoryEraseDoor()
        await door.write(1, to: "vices", when: "key", always: true)
        let marks = MemoryEraseMarks()
        #expect(await EraseRun(uid: "u", door: door, marks: marks).run(appleCode: nil) == .stopped(.failed, removing: true))
        #expect(await !door.calls.contains("account"))
    }

    /// Build 1.0 of 25 December 2026 ran a step `allowance` between the key and the account.
    @Test func anEraseBegunByTheBuildWithTheAllowanceStepGoesOn() throws {
        let json = Data(#"{"v":1,"uid":"u","next":"allowance","collection":26}"#.utf8)
        #expect(EraseMark(try JSON.decode(json)) == EraseMark(uid: "u", next: .account, collection: 26))
    }

    /// The SDK signs out by itself when a password change elsewhere ended the session: nobody signed in, and the
    /// account still there.
    @Test func anAccountTheServerRefusedToDeleteIsNeverWipedAsDone() async {
        let door = MemoryEraseDoor()
        await door.fail(at: "account", with: .needsProof)
        let marks = MemoryEraseMarks()
        #expect(await EraseRun(uid: "u", door: door, marks: marks).run(appleCode: nil) == .stopped(.needsProof, removing: true))
        #expect(await EraseRun.finishWipe(door: door, marks: marks) == false)
        #expect(marks.read() == EraseMark(uid: "u", next: .account, collection: Self.masters.count, refused: true))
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
        #expect(calls.filter { $0 == "revoke" || $0 == "drain" } == ["drain", "revoke"])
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
        #expect(await door.calls.filter { ["revoke", "account", "device"].contains($0) } == ["revoke", "account", "device"])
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
        let mark = EraseMark(uid: "u", next: .key, collection: 24)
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
        #expect(EraseTable.DeviceItem.allCases.filter { !$0.removedBySignOut } == [
            .settings, .appLockSetting, .keychainItem, .looseFiles, .notifications, .screenTime,
        ])
    }
}
