@preconcurrency import FirebaseAuth
@preconcurrency import FirebaseFirestore
import Foundation
import Store
import Testing

@testable import StoreFirebase

// Delete account on the emulators under the repo's firestore.rules (tools/store-emulator-tests.sh). The documents
// are seeded through the emulator's REST API as its `owner`, which skips the rules, so every collection can hold one
// without building each one's field set; every delete then goes through the client under the rules.

private enum Admin {
    static var base: String {
        "http://\(Emulators.host):\(Emulators.firestorePort)/v1/projects/\(Emulators.projectID)/databases/(default)/documents"
    }

    static func request(_ path: String, method: String, body: [String: Any]? = nil) async throws -> Data {
        var r = URLRequest(url: URL(string: base + path)!)
        r.httpMethod = method
        r.setValue("Bearer owner", forHTTPHeaderField: "Authorization")
        if let body {
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
            r.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, response) = try await URLSession.shared.data(for: r)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) || (method == "GET" && status == 404) else {
            throw URLError(.badServerResponse, userInfo: ["status": status, "path": path])
        }
        return data
    }

    static func put(_ collection: String, _ id: String, owner: String) async throws {
        let fields: [String: Any] = [
            "ownerID": ["stringValue": owner], "createdAt": ["timestampValue": "2026-12-01T09:00:00Z"],
        ]
        _ = try await request("/\(collection)/\(id)", method: "PATCH", body: ["fields": fields])
    }

    static func exists(_ path: String) async throws -> Bool {
        let data = try await request(path, method: "GET")
        return (try JSONSerialization.jsonObject(with: data) as? [String: Any])?["name"] != nil
    }

    /// The path of every document either in its id or in a value naming `uid`, in every collection the server holds:
    /// asked of the server, so a collection the app's own table lacks is found too.
    static func naming(_ uid: String, under parent: String = "") async throws -> [String] {
        var found: [String] = []
        let listed = try await request("\(parent):listCollectionIds", method: "POST", body: ["pageSize": 300])
        let ids = (try JSONSerialization.jsonObject(with: listed) as? [String: Any])?["collectionIds"] as? [String] ?? []
        for id in ids {
            var token = ""
            repeat {
                let data = try await request("\(parent)/\(id)?pageSize=300&showMissing=true&pageToken=\(token)", method: "GET")
                let page = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
                for document in page["documents"] as? [[String: Any]] ?? [] {
                    let path = "/" + (document["name"] as! String).components(separatedBy: "/documents/")[1]
                    if document["fields"] != nil, "\(path) \(document["fields"]!)".contains(uid) { found.append(path) }
                    if id == "households" { found += try await naming(uid, under: path) }
                }
                token = (page["nextPageToken"] as? String)?.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
            } while !token.isEmpty
        }
        return found
    }

    /// More than the sweep's page of 500, in one commit each.
    static func putMany(_ count: Int, _ collection: String, owner: String) async throws {
        let root = "projects/\(Emulators.projectID)/databases/(default)/documents"
        for start in stride(from: 0, to: count, by: 400) {
            let writes = (start..<min(start + 400, count)).map { i in
                ["update": ["name": "\(root)/\(collection)/many\(i)-\(owner)", "fields": ["ownerID": ["stringValue": owner]]]]
            }
            _ = try await request(":commit", method: "POST", body: ["writes": writes])
        }
    }

    private static func users(_ call: String, _ body: [String: Any]) async throws -> [String: Any] {
        var r = URLRequest(
            url: URL(string: "http://\(Emulators.host):\(Emulators.authPort)/identitytoolkit.googleapis.com/v1/projects/\(Emulators.projectID)/accounts:\(call)")!)
        r.httpMethod = "POST"
        r.setValue("Bearer owner", forHTTPHeaderField: "Authorization")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try JSONSerialization.jsonObject(with: try await URLSession.shared.data(for: r).0) as? [String: Any] ?? [:]
    }

    static func endSessions(_ uid: String) async throws {
        _ = try await users("update", ["localId": uid, "validSince": "\(Int(Date().timeIntervalSince1970))"])
    }

    static func hasUser(_ uid: String) async throws -> Bool { try await users("lookup", ["localId": [uid]])["users"] != nil }

    static func count(_ collection: String, owner: String) async throws -> Int {
        let query: [String: Any] = [
            "structuredQuery": [
                "from": [["collectionId": collection]],
                "where": [
                    "fieldFilter": [
                        "field": ["fieldPath": "ownerID"], "op": "EQUAL", "value": ["stringValue": owner],
                    ]
                ],
            ]
        ]
        let data = try await request(":runQuery", method: "POST", body: query)
        let rows = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] ?? []
        return rows.filter { $0["document"] != nil }.count
    }
}

/// Each collection holds one document of the person's, and coach photos eleven: two pages.
private let photos = 11

private func seedJournal(_ uid: String) async throws {
    for name in EraseTable.ownedCollections where name != "coachPhotos" {
        try await Admin.put(name, "\(name)-\(uid)", owner: uid)
    }
    for i in 0..<photos { try await Admin.put("coachPhotos", "photo\(i)-\(uid)", owner: uid) }
    _ = try await Admin.request("/keys/\(uid)", method: "PATCH", body: ["fields": ["keyID": ["stringValue": "k"]]])
    _ = try await Admin.request("/summaries/\(uid)", method: "PATCH", body: ["fields": ["windowDays": ["integerValue": "90"]]])
}

private func journalLeft(_ uid: String) async throws -> [String: Int] {
    var left: [String: Int] = [:]
    for name in EraseTable.ownedCollections {
        let n = try await Admin.count(name, owner: uid)
        if n > 0 { left[name] = n }
    }
    if try await Admin.exists("/keys/\(uid)") { left["keys"] = 1 }
    if try await Admin.exists("/summaries/\(uid)") { left["summaries"] = 1 }
    return left
}

private actor Calls {
    var wiped: [[EraseTable.DeviceItem]] = []
    func addWipe(_ items: [EraseTable.DeviceItem]) { wiped.append(items) }
}

private struct Person {
    let handles: FirebaseHandles
    let uid: String
    let key: JournalKey
    let store: FirestoreStore
    let files: EraseFiles
    let keys: MemoryJournalKeyStore
    let marks: FileEraseMarks
    let calls = Calls()

    static func make(_ label: String, persistent: Bool = false) async throws -> Person {
        let handles = try Emulators.app(label, persistent: persistent)
        let uid = try await Emulators.signUp(handles)
        let key = JournalKey.generate()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("erase-\(label)-\(UUID().uuidString)")
        let files = EraseFiles(
            outbox: root.appendingPathComponent("outbox"), deviceFiles: root.appendingPathComponent("device/\(uid)"))
        let store = try FirestoreStore(
            handles: handles, uid: uid, sealer: key.sealer, outboxDirectory: files.outbox, deviceFiles: files.deviceFiles)
        try FileManager.default.createDirectory(at: files.deviceFiles, withIntermediateDirectories: true)
        try Data("sealed".utf8).write(to: files.deviceFiles.appendingPathComponent("file"))
        let keys = MemoryJournalKeyStore()
        try keys.save(uid: uid, journalKey: key, recoveryKey: nil)
        return Person(
            handles: handles, uid: uid, key: key, store: store, files: files, keys: keys,
            marks: FileEraseMarks(url: root.appendingPathComponent("erase-mark.json")))
    }

    /// `open` false is a launch that resumes: no journal is open.
    func door(open: Bool = true, patience: Duration = .seconds(30)) -> FirestoreEraseDoor {
        let uid = uid
        let calls = calls
        return FirestoreEraseDoor(
            handles: handles, uid: uid, store: open ? store : nil, files: files, keys: keys, wait: .seconds(2), patience: patience,
            reopen: { [handles] in handles.reopened().firestore }, wipeApp: { await calls.addWipe($0) })
    }

    func expectPhoneCleared() async {
        let fm = FileManager.default
        #expect(!fm.fileExists(atPath: files.outbox.path))
        #expect(!fm.fileExists(atPath: files.deviceFiles.path))
        #expect((try? keys.read(uid: uid)) == nil)
        #expect(marks.read() == nil)
        #expect(await calls.wiped.last == EraseTable.DeviceItem.allCases)
        #expect(handles.auth.currentUser == nil)
    }
}

/// A door that dies at one call, before or after the call reaches the server: the quit a person can make at any
/// moment. The mark is written only between calls, so a kill inside the app's process stops at the same places.
private actor KillingDoor: EraseDoor {
    struct Killed: Error {}
    let inner: FirestoreEraseDoor
    let at: String
    let occurrence: Int
    let after: Bool
    private var seen: [String: Int] = [:]
    private(set) var killed = false

    init(_ inner: FirestoreEraseDoor, at: String, occurrence: Int = 1, after: Bool) {
        self.inner = inner
        self.at = at
        self.occurrence = occurrence
        self.after = after
    }

    private func around<T>(_ name: String, _ body: () async throws(EraseFailure) -> T) async throws(EraseFailure) -> T {
        seen[name, default: 0] += 1
        let hit = !killed && name == at && seen[name] == occurrence
        if hit && !after {
            killed = true
            throw .failed
        }
        let value = try await body()
        if hit {
            killed = true
            throw .failed
        }
        return value
    }

    func drain() async throws(EraseFailure) { try await around("drain") { () async throws(EraseFailure) in try await inner.drain() } }
    func revokeApple(authorizationCode: String) async throws(EraseFailure) {}
    func leaveHouseholds() async throws(EraseFailure) {
        try await around("leave") { () async throws(EraseFailure) in try await inner.leaveHouseholds() }
    }
    func deletePage(of collection: String, limit: Int) async throws(EraseFailure) -> Int {
        try await around("delete:\(collection)") { () async throws(EraseFailure) in
            try await inner.deletePage(of: collection, limit: limit)
        }
    }
    func countLeft(in collection: String) async throws(EraseFailure) -> Int { try await inner.countLeft(in: collection) }
    func startFresh() async throws(EraseFailure) { try await inner.startFresh() }
    func deleteKey() async throws(EraseFailure) { try await around("key") { () async throws(EraseFailure) in try await inner.deleteKey() } }
    func deleteAccount() async throws(EraseFailure) {
        try await around("account") { () async throws(EraseFailure) in try await inner.deleteAccount() }
    }
    func wipeDevice(_ items: [EraseTable.DeviceItem]) async throws(EraseFailure) {
        try await around("device") { () async throws(EraseFailure) in try await inner.wipeDevice(items) }
    }
}

@Suite(.enabled(if: Emulators.enabled), .serialized, .timeLimit(.minutes(5)))
struct EraseEmulatorTests {
    init() async throws { try await Emulators.warmUp() }

    @Test func theWholeEraseLeavesNothingOfTheirsAndEverythingOfAnyoneElse() async throws {
        let a = try await Person.make("erase-a", persistent: true)
        let b = try await Person.make("erase-b")
        try await seedJournal(a.uid)
        try await seedJournal(b.uid)
        try await Admin.putMany(620, "activities", owner: a.uid)
        let bBefore = try await Set(Admin.naming(b.uid))
        #expect(try await Admin.naming(a.uid).count == 620 + EraseTable.ownedCollections.count + photos + 1)

        let doorA = a.store.householdDoor(journalKey: a.key)
        let started = try await doorA.create()
        let shown = try await doorA.invite(to: started, sent: false)
        _ = try await b.store.householdDoor(journalKey: b.key).join(with: shown.invite)

        let unused = try await doorA.invite(to: started, sent: true)
        #expect(try await Admin.exists("/householdInvites/\(unused.invite.inviteID)"))
        for shelf in ["summaries", "eveningSpans"] { try await Admin.put("households/\(started.hid)/\(shelf)", a.uid, owner: a.uid) }

        let outcome = await EraseRun(uid: a.uid, door: a.door(), marks: a.marks).run(appleCode: nil)
        #expect(outcome == .finished)
        // The household is still b's: it keeps who started it.
        #expect(try await Admin.naming(a.uid) == ["/households/\(started.hid)"])
        #expect(try await Set(Admin.naming(b.uid)).isSuperset(of: bBefore))
        #expect(try await !Admin.exists("/householdInvites/\(unused.invite.inviteID)"))
        for shelf in ["summaries", "eveningSpans"] {
            #expect(try await !Admin.exists("/households/\(started.hid)/\(shelf)/\(a.uid)"), "\(shelf)")
        }

        let household = try await b.handles.firestore.collection("households").document(started.hid)
            .getDocument(source: .server)
        #expect(household.data()?["members"] as? [String] == [b.uid])
        #expect(try await !Admin.exists("/households/\(started.hid)/keys/\(a.uid)"))
        #expect(try await Admin.exists("/households/\(started.hid)/keys/\(b.uid)"))
        await a.expectPhoneCleared()
    }

    @Test func everyStepCanRunTwiceAndTheLastMemberOutDeletesTheHousehold() async throws {
        let a = try await Person.make("erase-twice")
        try await seedJournal(a.uid)
        let started = try await a.store.householdDoor(journalKey: a.key).create()
        let door = a.door()

        try await door.drain()
        try await door.drain()
        try await door.leaveHouseholds()
        try await door.leaveHouseholds()
        #expect(try await !Admin.exists("/households/\(started.hid)"))
        for name in EraseTable.ownedCollections {
            while try await door.deletePage(of: name, limit: EraseTable.pageSize(name)) > 0 {}
            #expect(try await door.deletePage(of: name, limit: EraseTable.pageSize(name)) == 0)
        }
        try await door.deleteKey()
        try await door.deleteKey()
        try await door.deleteAccount()
        await #expect(throws: EraseFailure.needsProof) { try await door.deleteAccount() }
        try await door.wipeDevice(EraseTable.DeviceItem.allCases)
        try await door.wipeDevice(EraseTable.DeviceItem.allCases)
        #expect(try await journalLeft(a.uid) == [:])
        await a.expectPhoneCleared()
    }

    /// A quit at each step, before and after the step reached the server, then the next launch: with the person
    /// still signed in it resumes from the mark with no journal open; with nobody signed in (the account is gone)
    /// it finishes clearing the phone; with no mark the account is whole and nothing was removed.
    @Test(arguments: [
        ("drain", 1), ("leave", 1), ("delete:activities", 1), ("delete:coachPhotos", 2), ("delete:mealExtras", 1),
        ("key", 1), ("account", 1), ("device", 1),
    ])
    func aQuitAtEachStepResumesAtTheNextLaunch(step: String, occurrence: Int) async throws {
        for after in [false, true] {
            let a = try await Person.make("erase-kill")
            try await seedJournal(a.uid)
            let started = try await a.store.householdDoor(journalKey: a.key).create()
            let killing = KillingDoor(a.door(), at: step, occurrence: occurrence, after: after)

            let first = await EraseRun(uid: a.uid, door: killing, marks: a.marks).run(appleCode: nil)
            #expect(await killing.killed, "\(step) after: \(after)")
            guard case .stopped(.failed, let removing) = first else {
                Issue.record("\(step) after: \(after) ran to \(first)")
                continue
            }

            if a.marks.read() == nil {
                #expect(step == "drain" && !removing)
                #expect(try await journalLeft(a.uid).count == EraseTable.ownedCollections.count + 2)
                #expect(try await Admin.exists("/households/\(started.hid)"))
                #expect(await EraseRun(uid: a.uid, door: a.door(), marks: a.marks).run(appleCode: nil) == .finished)
            } else if a.handles.auth.currentUser == nil {
                #expect(["account", "device"].contains(a.marks.read()?.next.rawValue ?? ""), "\(step) after: \(after)")
                #expect(await EraseRun.finishWipe(door: a.door(open: false), marks: a.marks))
            } else {
                #expect(removing)
                let resumed = EraseRun(uid: a.uid, door: a.door(open: false), marks: a.marks)
                #expect(resumed.resuming)
                #expect(await resumed.run(appleCode: nil) == .finished, "\(step) after: \(after)")
            }
            #expect(try await journalLeft(a.uid) == [:], "\(step) after: \(after)")
            #expect(try await !Admin.exists("/households/\(started.hid)"))
            await a.expectPhoneCleared()
        }
    }

    @Test func offlineStopsBeforeAnythingIsRemoved() async throws {
        let a = try await Person.make("erase-offline")
        try await seedJournal(a.uid)
        try await a.handles.firestore.disableNetwork()
        let outcome = await EraseRun(uid: a.uid, door: a.door(), marks: a.marks).run(appleCode: nil)
        #expect(outcome == .stopped(.offline, removing: false))
        #expect(a.marks.read() == nil)
        #expect(try await journalLeft(a.uid).count == EraseTable.ownedCollections.count + 2)
        #expect(a.handles.auth.currentUser?.uid == a.uid)
        #expect((try? a.keys.read(uid: a.uid)) != nil)
        try await a.handles.firestore.enableNetwork()
        #expect(await EraseRun(uid: a.uid, door: a.door(), marks: a.marks).run(appleCode: nil) == .finished)
        #expect(try await journalLeft(a.uid) == [:])
    }

    @Test func anotherSignedInAccountIsNeverTouched() async throws {
        let a = try await Person.make("erase-mine")
        let b = try await Person.make("erase-theirs")
        try await seedJournal(b.uid)
        // A door for b's uid on a's sign-in: the rules refuse every read and the account step refuses a's user.
        let wrong = FirestoreEraseDoor(
            handles: a.handles, uid: b.uid, store: nil, files: a.files, keys: a.keys,
            reopen: { a.handles.firestore }, wipeApp: { _ in })
        await #expect(throws: EraseFailure.failed) { _ = try await wrong.deletePage(of: "activities", limit: 500) }
        await #expect(throws: EraseFailure.failed) { try await wrong.deleteAccount() }
        await #expect(throws: EraseFailure.failed) { try await wrong.deleteKey() }
        #expect(a.handles.auth.currentUser?.uid == a.uid)
        #expect(try await journalLeft(b.uid).count == EraseTable.ownedCollections.count + 2)
    }

    /// The app listens to the consent in `accountState/{uid}` from the moment the journal opens.
    @Test(arguments: [false, true]) func aDocumentTheAppHasBeenListeningToIsSweptToo(listening: Bool) async throws {
        let a = try await Person.make("erase-listened", persistent: true)
        let ref = a.handles.firestore.collection("accountState").document(a.uid)
        let registration = ref.addSnapshotListener(includeMetadataChanges: true) { _, _ in }
        try await Task.sleep(for: .seconds(1))
        try await Admin.put("accountState", a.uid, owner: a.uid)
        try await Task.sleep(for: .seconds(1))
        if !listening { registration.remove() }
        #expect(await EraseRun(uid: a.uid, door: a.door(), marks: a.marks).run(appleCode: nil) == .finished)
        #expect(try await Admin.naming(a.uid) == [])
    }

    /// The session ends as it does when the password is changed on another phone. The SDK then signs out by itself, so
    /// nobody signed in must not read as nobody left to delete.
    @Test func aSessionEndedElsewhereLeavesTheAccountToBeSignedInToAgain() async throws {
        let a = try await Person.make("erase-ended")
        let email = try #require(a.handles.auth.currentUser?.email)
        try await seedJournal(a.uid)
        try await Task.sleep(for: .seconds(1.1))
        try await Admin.endSessions(a.uid)

        let run = EraseRun(uid: a.uid, door: a.door(), marks: a.marks)
        #expect(await run.run(appleCode: nil) == .stopped(.needsProof, removing: true))
        #expect(await run.run(appleCode: nil) == .stopped(.needsProof, removing: true))
        #expect(await EraseRun.finishWipe(door: a.door(open: false), marks: a.marks) == false)
        #expect(try await Admin.hasUser(a.uid))
        #expect(FileManager.default.fileExists(atPath: a.files.deviceFiles.path))

        try await Task.sleep(for: .seconds(1.1))
        _ = try await a.handles.auth.signIn(withEmail: email, password: Emulators.password)
        #expect(await run.run(appleCode: nil) == .finished)
        #expect(try await !Admin.hasUser(a.uid))
        #expect(try await journalLeft(a.uid) == [:])
        await a.expectPhoneCleared()
    }

    /// The rules never ask whether the account exists, so a second phone's sign-in could write until its token ran out.
    @Test func aSecondPhoneLearnsTheAccountIsGoneAndStartsItNoNewJournal() async throws {
        let a = try await Person.make("erase-first")
        let email = try #require(a.handles.auth.currentUser?.email)
        let second = try Emulators.app("erase-second")
        _ = try await second.auth.signIn(withEmail: email, password: Emulators.password)
        let auth = AccountAuth(second)
        #expect(await auth.goneUser() == nil)
        #expect(await EraseRun(uid: a.uid, door: a.door(), marks: a.marks).run(appleCode: nil) == .finished)

        let gone = Calls()
        let directory = FirestoreKeyDirectory(second.firestore) {
            guard await auth.goneUser() == a.uid else { return false }
            await gone.addWipe([])
            return true
        }
        let record = KeyRecord(journalKey: .generate(), recoveryKey: .generate(), uid: a.uid, now: Date())
        await #expect(throws: KeyDirectoryError.unavailable) { _ = try await directory.createIfAbsent(uid: a.uid, record) }
        #expect(await gone.wiped.count == 1)
        #expect(second.auth.currentUser == nil)
        #expect(try await journalLeft(a.uid) == [:])
    }

    /// After a fresh start the sweep goes on with a new Firestore, and the phone is cleared of that one too.
    @Test func aFreshStartHalfWayChangesNothingElse() async throws {
        let a = try await Person.make("erase-fresh", persistent: true)
        try await seedJournal(a.uid)
        let door = a.door()
        #expect(try await door.countLeft(in: "coachPhotos") == photos)
        #expect(try await door.deletePage(of: "coachPhotos", limit: 10) == 10)
        try await door.startFresh()
        #expect(try await door.countLeft(in: "coachPhotos") == 1)
        try a.marks.write(EraseMark(uid: a.uid))
        #expect(await EraseRun(uid: a.uid, door: door, marks: a.marks).run(appleCode: nil) == .finished)
        #expect(try await Admin.naming(a.uid) == [])
        await a.expectPhoneCleared()
    }

    /// Firestore holds a write for a connection and never fails it.
    @Test func aLineCutBetweenAReadAndItsDeleteStopsItAndTryAgainFinishes() async throws {
        let a = try await Person.make("erase-cut", persistent: true)
        try await seedJournal(a.uid)
        let door = a.door(patience: .seconds(2))
        try a.marks.write(EraseMark(uid: a.uid, next: .key))
        try await a.handles.firestore.disableNetwork()
        let run = EraseRun(uid: a.uid, door: door, marks: a.marks)
        #expect(await run.run(appleCode: nil) == .stopped(.offline, removing: true))
        try await a.handles.firestore.enableNetwork()
        #expect(await run.run(appleCode: nil) == .finished)
        #expect(try await Admin.naming(a.uid) == [])
    }

    @Test func changesNotSentStopItBeforeAnythingGoes() async throws {
        let a = try await Person.make("erase-unsent")
        try await seedJournal(a.uid)
        try await a.handles.firestore.disableNetwork()
        // A write with no line in the outbox, as the consent's is.
        a.handles.firestore.collection("vices").document("vices-\(a.uid)").updateData(["archived": true]) { _ in }
        #expect(await EraseRun(uid: a.uid, door: a.door(), marks: a.marks).run(appleCode: nil) == .stopped(.unsynced(1), removing: false))
        #expect(a.marks.read() == nil)
        #expect(try await journalLeft(a.uid).count == EraseTable.ownedCollections.count + 2)
    }

    @Test func theWipeWorksWithNobodySignedIn() async throws {
        let a = try await Person.make("erase-nobody")
        try a.handles.auth.signOut()
        try await a.door(open: false).wipeDevice(EraseTable.DeviceItem.allCases)
        await a.expectPhoneCleared()
    }
}

@Suite struct EraseAuthAnswers {
    private func auth(_ code: AuthErrorCode) -> NSError { NSError(domain: AuthErrorDomain, code: code.rawValue) }

    @Test func anOldSignInAsksForProofAndAGoneUserCountsAsDone() {
        #expect(AccountAuth.deleteAnswer(auth(.requiresRecentLogin)) == .failure(.needsProof))
        #expect(AccountAuth.deleteAnswer(auth(.networkError)) == .failure(.offline))
        #expect(AccountAuth.deleteAnswer(auth(.userNotFound)) == .gone)
        // A password changed elsewhere ends the session the same way, and the account is still there.
        #expect(AccountAuth.deleteAnswer(auth(.userTokenExpired)) == .failure(.needsProof))
        #expect(AccountAuth.deleteAnswer(auth(.invalidUserToken)) == .failure(.needsProof))
        #expect(AccountAuth.deleteAnswer(auth(.internalError)) == .failure(.failed))
        #expect(AccountAuth.deleteAnswer(NSError(domain: "other", code: 1)) == .failure(.failed))
    }

    @Test func firestoreOutagesReadAsOffline() {
        let e = { (c: FirestoreErrorCode.Code) in NSError(domain: FirestoreErrorDomain, code: c.rawValue) }
        #expect(FirestoreEraseDoor.firestoreFailure(e(.unavailable)) == .offline)
        #expect(FirestoreEraseDoor.firestoreFailure(e(.deadlineExceeded)) == .offline)
        #expect(FirestoreEraseDoor.firestoreFailure(e(.permissionDenied)) == .failed)
    }
}
