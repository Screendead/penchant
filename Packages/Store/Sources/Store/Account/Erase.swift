import Foundation

/// Delete account, in the order it runs (`data-sync-and-sealing.md` section 10). Data goes before the Auth user:
/// Firebase never reissues a uid, so documents left behind a deleted user could never be reached again.
public enum EraseStep: String, CaseIterable, Sendable {
    /// While the account can still prove it is a member: a household's documents are reached only through
    /// membership. Needs no household key.
    case leaveHouseholds
    /// Every name in `EraseTable.ownedCollections`, a page at a time, read from the server.
    case collections
    /// `keys/{uid}`, and the server's `summaries/{uid}`: after the collections, since a keychain copy is useless without it and the sweep needs none.
    case key
    /// The Auth user, after a last look finds nothing left. Refused as `needsProof` when the sign-in is too old.
    case account
    /// This phone: `EraseTable.deviceWipe`.
    case device
}

/// What erase sweeps and what it leaves on the phone.
public enum EraseTable {
    /// Every collection whose documents carry the person's `ownerID`: `OWNED_COLLECTIONS` in master's
    /// `functions/cleanup.js`, name for name. A new owned collection joins both lists in the same change.
    public static let ownedCollections: [String] = [
        "activities", "vices", "dayNotes", "urges", "checkIns", "moods", "trainingProfiles", "trainingSessions",
        "coachState", "coachMessages", "meals", "coachPhotos", "weighIns", "kitchenItems", "mealPlans", "foodSpend",
        "dependents", "coachThread", "dayStates", "screenDays", "appState", "accountState", "shoppingLists",
        "mealExtras", "dateMarkers", "calls",
    ]

    /// Deletes in one batch. A coach photo's document is half a megabyte, so a page of them is small.
    public static func pageSize(_ collection: String) -> Int { collection == "coachPhotos" ? 10 : 500 }

    /// What `EraseStep.device` removes, and what sign-out removes of it.
    public enum DeviceItem: String, CaseIterable, Sendable {
        case firestoreCache, outbox, sealedDeviceFiles, diagnosticsLog, settings, appLockSetting, keychainItem
        /// Exports, reports, Health's reading places, and what the older app left in the same folders.
        case looseFiles
        /// Waiting and shown, and a session's Live Activity.
        case notifications
        /// The apps chosen to be counted, and the counting itself.
        case screenTime
        /// The App Group snapshot widgets, controls and Siri read: plaintext habit names and totals.
        case widgetSnapshot
        /// The Watch's application context, which holds the same names.
        case watchContext

        /// Sign-out keeps the keychain item (the journal key comes back with the next sign-in) and the App lock
        /// setting, which belongs to the phone.
        public var removedBySignOut: Bool {
            switch self {
            case .firestoreCache, .outbox, .sealedDeviceFiles, .diagnosticsLog, .widgetSnapshot, .watchContext: true
            case .settings, .appLockSetting, .keychainItem, .looseFiles, .notifications, .screenTime: false
            }
        }
    }
}

public enum EraseFailure: Error, Equatable, Sendable {
    case offline
    /// This many changes have not reached the server; a write still queued could land after the sweep and
    /// outlive its owner.
    case unsynced(Int)
    /// The sign-in is too old for the server to delete the account: prove identity again, then resume.
    case needsProof
    case failed
}

/// The server and the phone as erase reaches them. Every read is from the server, so offline a step throws
/// `offline` instead of queueing deletes it cannot confirm. A resumed run can repeat the step it stopped in, so
/// each call succeeds when its work is already done: no household left, no key record, no signed-in user.
public protocol EraseDoor: Sendable {
    /// Waits for queued writes to land. Nothing has been removed when this throws.
    func drain() async throws(EraseFailure)
    /// Revokes the Sign in with Apple token with the one-use code a fresh Apple sign-in gave.
    func revokeApple(authorizationCode: String) async throws(EraseFailure)
    /// Leaves every household the person is in, by id; the last member out deletes it.
    func leaveHouseholds() async throws(EraseFailure)
    /// Deletes up to `limit` of the person's documents in `collection`; how many it deleted, 0 when none are left.
    func deletePage(of collection: String, limit: Int) async throws(EraseFailure) -> Int
    /// How many of the person's documents the server holds in `collection`, whatever this phone's copy says.
    func countLeft(in collection: String) async throws(EraseFailure) -> Int
    /// Forgets this phone's copy, so the next page is the server's alone.
    func startFresh() async throws(EraseFailure)
    func deleteKey() async throws(EraseFailure)
    func deleteAccount() async throws(EraseFailure)
    /// Must succeed with nobody signed in: a resumed run reaches it after the account is gone.
    func wipeDevice(_ items: [EraseTable.DeviceItem]) async throws(EraseFailure)
}

/// Where a started erase has got to. It holds a uid and a step and nothing else, in plaintext outside the journal's
/// sealed files, so a launch can read it with nobody signed in and no key. Apple's code is one-use and is never
/// stored: a mark exists only once the first token is revoked.
public struct EraseMark: Equatable, Sendable {
    public var uid: String
    public var next: EraseStep
    /// Index into `EraseTable.ownedCollections` of the collection being swept.
    public var collection: Int
    /// The server refused to delete the user, so the account is still there whoever is signed in.
    public var refused: Bool

    public init(uid: String, next: EraseStep = .leaveHouseholds, collection: Int = 0, refused: Bool = false) {
        self.uid = uid
        self.next = next
        self.collection = collection
        self.refused = refused
    }

    public var json: JSONValue {
        var o = JSONObject(["v": .int(1), "uid": .string(uid), "next": .string(next.rawValue), "collection": .int(Int64(collection))])
        if refused { o["refused"] = .bool(true) }
        return .object(o)
    }

    public init?(_ v: JSONValue) {
        guard let o = v.object, let uid = o["uid"]?.string, let step = o["next"]?.string, let next = Self.step(step)
        else { return nil }
        self.init(uid: uid, next: next, collection: Int(o["collection"]?.int ?? 0), refused: o["refused"]?.bool ?? false)
    }

    /// Build 1.0 of 25 December 2026 had a step `allowance` between the key and the account.
    private static func step(_ name: String) -> EraseStep? { name == "allowance" ? .account : EraseStep(rawValue: name) }
}

public protocol EraseMarks: Sendable {
    func read() -> EraseMark?
    /// Durable before it returns: the step it names may then run.
    func write(_ mark: EraseMark) throws
    func clear()
}

/// The mark as one file, written to a temporary name and renamed so a kill leaves the old mark or the new one.
public struct FileEraseMarks: EraseMarks {
    let url: URL
    public init(url: URL) { self.url = url }

    public func read() -> EraseMark? {
        (try? Data(contentsOf: url)).flatMap { try? JSON.decode($0) }.flatMap(EraseMark.init)
    }

    public func write(_ mark: EraseMark) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSON.encode(mark.json).write(to: url, options: .atomic)
    }

    public func clear() { try? FileManager.default.removeItem(at: url) }
}

public struct EraseProgress: Equatable, Sendable {
    public let step: EraseStep
    /// Collections swept so far, of `EraseTable.ownedCollections.count`.
    public let collectionsDone: Int

    public init(step: EraseStep, collectionsDone: Int) {
        self.step = step
        self.collectionsDone = collectionsDone
    }
}

public enum EraseOutcome: Equatable, Sendable {
    case finished
    /// `removing` false: the account is whole and nothing says otherwise. True: the mark stays and the next
    /// launch, or Try again, resumes at the step that stopped.
    case stopped(EraseFailure, removing: Bool)
}

/// One run of delete account, new or resumed. The caller has already proved identity (a password re-entered, or a
/// fresh Apple sign-in whose code it passes here).
public struct EraseRun: Sendable {
    let uid: String
    let door: any EraseDoor
    let marks: any EraseMarks

    public init(uid: String, door: any EraseDoor, marks: any EraseMarks) {
        self.uid = uid
        self.door = door
        self.marks = marks
    }

    /// A mark for another uid is that account's unfinished wipe; `finishWipe` clears it first.
    public var resuming: Bool { marks.read()?.uid == uid }

    /// `appleCode` is revoked whenever one is passed: on the first run, and again on a resumed run that had to
    /// prove identity a second time, since that fresh Apple sign-in minted a token of its own.
    public func run(appleCode: String?, progress: @Sendable (EraseProgress) -> Void = { _ in }) async -> EraseOutcome {
        var mark: EraseMark
        if let held = marks.read(), held.uid == uid {
            mark = held
            if let appleCode {
                do { try await door.revokeApple(authorizationCode: appleCode) } catch { return .stopped(error, removing: true) }
            }
        } else {
            do {
                try await door.drain()
                if let appleCode { try await door.revokeApple(authorizationCode: appleCode) }
            } catch {
                return .stopped(error, removing: false)
            }
            mark = EraseMark(uid: uid)
            do { try marks.write(mark) } catch { return .stopped(.failed, removing: false) }
        }
        do throws(EraseFailure) {
            while true {
                progress(EraseProgress(step: mark.next, collectionsDone: mark.next == .leaveHouseholds ? 0 : mark.collection))
                switch mark.next {
                case .leaveHouseholds:
                    try await door.leaveHouseholds()
                    mark.next = .collections
                case .collections:
                    let names = EraseTable.ownedCollections
                    while mark.collection < names.count {
                        let name = names[mark.collection]
                        while try await door.deletePage(of: name, limit: EraseTable.pageSize(name)) > 0 {}
                        mark.collection += 1
                        try? marks.write(mark)
                        progress(EraseProgress(step: .collections, collectionsDone: mark.collection))
                    }
                    mark.next = .key
                case .key:
                    try await door.deleteKey()
                    mark.next = .account
                case .account:
                    try await lastLook()
                    do throws(EraseFailure) { try await door.deleteAccount() } catch {
                        mark.refused = error == .needsProof
                        try? marks.write(mark)
                        throw error
                    }
                    mark.next = .device
                case .device:
                    try await door.wipeDevice(EraseTable.DeviceItem.allCases)
                    marks.clear()
                    return .finished
                }
                try? marks.write(mark)
            }
        } catch {
            return .stopped(error, removing: true)
        }
    }

    /// Everything again until a whole pass finds nothing: another phone may write to a collection already swept, and
    /// once the user is deleted nobody can reach what it left.
    private func lastLook() async throws(EraseFailure) {
        for _ in 0..<5 {
            var found = 0
            try await door.leaveHouseholds()
            for name in EraseTable.ownedCollections {
                while true {
                    let gone = try await door.deletePage(of: name, limit: EraseTable.pageSize(name))
                    if gone == 0 { break }
                    found += gone
                }
            }
            try await door.deleteKey()
            if found > 0 { continue }
            // A query's answer goes through this phone's copy, and a document it wrongly believes deleted is left out: once
            // seen on the emulators (25 December 2026), with nothing to say so. A count is the server's own.
            var hidden = 0
            for name in EraseTable.ownedCollections { hidden += try await door.countLeft(in: name) }
            NSLog("ERASE hidden %d", hidden)
            if hidden == 0 { return }
            try await door.startFresh()
        }
        throw .failed
    }

    /// A launch that finds a mark at `account` or `device` with nobody signed in: every document is gone and only
    /// this phone is left to clear. At `account` a kill can land between the server deleting the user and the mark
    /// moving on. A `refused` mark is an account that is still there: signing in again finishes it.
    /// True when it ran.
    public static func finishWipe(door: any EraseDoor, marks: any EraseMarks) async -> Bool {
        guard let mark = marks.read(), mark.next == .device || (mark.next == .account && !mark.refused) else { return false }
        guard (try? await door.wipeDevice(EraseTable.DeviceItem.allCases)) != nil else { return false }
        marks.clear()
        return true
    }
}
