import Foundation
import Testing

@testable import Store

private let key = JournalKey.generate()
private let sealer = key.sealer
private let day = DayKey(year: 2026, month: 12, day: 18)!

/// The stored document a write would leave, with server times as the epoch, for the readers.
private func stored(_ w: DocumentWrite) -> StoredDocument {
    StoredDocument(
        id: w.id,
        data: w.fields.compactMap { f in
            switch f.value {
            case .value(let v): (f.name, v)
            case .serverTime: (f.name, .timestamp(seconds: 0, nanoseconds: 0))
            case .delete: nil
            }
        })
}

private func opened(_ w: DocumentWrite) throws -> JSONObject {
    guard case .value(.bytes(let envelope))? = w["sealed"] else { throw WriteRefusal.badShape }
    return try sealer.openFields(envelope, context: SealContext.document(w.collection.rawValue, w.id))
}

/// Every kind of write the store makes, as the emulator rules test also replays them.
func everyWrite(uid: String, sealer: Sealer) throws -> [DocumentWrite] {
    var habit = Habit(id: "h1", ownerID: uid, name: "Coffee", unit: .drink, category: .caffeine)
    habit.line = HabitLine(amount: 3, period: .day)
    var content = EntryContent(JSONObject(), keepRest: true)
    content.note = "after lunch"
    content.loggedVia = .oneTap
    let at = Date(timeIntervalSince1970: 1_766_000_000)
    return [
        try Writes.createHabit(habit, sealer: sealer),
        try Writes.updateHabit(habit, sealer: sealer),
        Writes.archiveHabit(id: "h1", archived: true),
        try Writes.createEntry(
            id: "e1", ownerID: uid, viceID: "h1", measure: Measure.whole(2).stored(), createdAt: at, content: content,
            sealer: sealer),
        try Writes.createEntry(
            id: "e2", ownerID: uid, viceID: "h1", measure: Measure.fine(0.5).stored(), createdAt: at,
            content: content, sealer: sealer),
        try Writes.updateEntry(id: "e1", measure: Measure.fine(1.5).stored(), createdAt: at, content: content, sealer: sealer),
        try Writes.setDayNote(ownerID: uid, day: day, content: DayNote.content(text: "Long day"), replacing: false, sealer: sealer),
        try Writes.setDayNote(ownerID: uid, day: day, content: DayNote.content(text: "Longer"), replacing: true, sealer: sealer),
        Writes.delete(.activities, id: "e2"),
        Writes.delete(.dayNotes, id: DayNote.id(ownerID: uid, day: day)),
        Writes.keyRecord(
            uid: uid, KeyRecord(journalKey: key, recoveryKey: .generate(), uid: uid, now: at)),
    ]
}

@Suite struct WritesFitTheRules {
    @Test func everyWriteFitsTheCollectionTable() throws {
        for w in try everyWrite(uid: "u1", sealer: sealer) {
            #expect(CollectionTable.violations(w).isEmpty, "\(w.op) \(w.path): \(CollectionTable.violations(w))")
        }
    }

    @Test func aHabitIsCreatedWithExactlyItsFourFields() throws {
        let w = try Writes.createHabit(Habit(id: "h", ownerID: "u", name: "Tea", unit: .item, category: .caffeine), sealer: sealer)
        #expect(w.fields.map(\.name) == ["sealed", "ownerID", "createdAt", "archived"])
        let c = try opened(w)
        #expect(c.keys == ["name", "unit", "category"])
        #expect(c["name"] == .string("Tea"))
    }

    @Test func aHabitReadsBackWithUnknownKeysKept() throws {
        var h = Habit(id: "h", ownerID: "u", name: "Wine", unit: .drink, category: .alcohol)
        h.strength = HabitStrength(unit: .ukUnit, servingMl: 175, abv: 12)
        h.rest = JSONObject(["fromALaterBuild": .string("kept")])
        let w = try Writes.createHabit(h, sealer: sealer)
        let back = Habit(id: "h", document: stored(w), opened: try opened(w))
        #expect(back.name == "Wine" && back.unit == .drink && back.category == .alcohol && !back.archived)
        #expect(back.strength == h.strength)
        #expect(back.rest == h.rest)
    }

    @Test func aHabitsOtherNamesRoundTripInsideTheEnvelope() throws {
        var h = Habit(id: "h", ownerID: "u", name: "Cigarettes", unit: .item, category: .nicotine)
        #expect(h.aliases == nil)
        h.aliases = ["cigs", "smokes"]
        h.rest = JSONObject(["fromALaterBuild": .string("kept")])
        let w = try Writes.createHabit(h, sealer: sealer)
        #expect(w.fields.map(\.name) == ["sealed", "ownerID", "createdAt", "archived"])
        let c = try opened(w)
        #expect(c.keys == ["name", "unit", "category", "aliases", "fromALaterBuild"])
        let back = Habit(id: "h", document: stored(w), opened: c)
        #expect(back.aliases == ["cigs", "smokes"])
        #expect(back.rest == h.rest)

        h.aliases = []
        let emptied = try Writes.updateHabit(h, sealer: sealer)
        #expect(Habit(id: "h", document: stored(emptied), opened: try opened(emptied)).aliases == [])
    }

    @Test func otherNamesNeverStoredReadAsNilAndJunkIsDropped() {
        let doc = StoredDocument(id: "h", data: [("sealed", .bytes(Data()))])
        #expect(Habit(id: "h", document: doc, opened: JSONObject(["name": .string("Tea")])).aliases == nil)
        #expect(Habit(id: "h", document: doc, opened: JSONObject(["aliases": .string("cuppa")])).aliases == nil)
        let junk: JSONValue = .array(
            [.string(" cuppa "), .int(3), .string(""), .string("CUPPA"), .string(String(repeating: "a", count: 61)), .string("brew")]
                + (1...20).map { .string("n\($0)") })
        let read = Habit(id: "h", document: doc, opened: JSONObject(["aliases": junk])).aliases
        #expect(read?.prefix(2) == ["cuppa", "brew"])
        #expect(read?.count == Limits.maxAliases)
    }

    @Test func aHabitWithTheMostOtherNamesStillSeals() throws {
        var h = Habit(
            id: "h", ownerID: "u", name: String(repeating: "n", count: TextBound.habitName.limit), unit: .item,
            category: .other)
        h.unitLabel = String(repeating: "u", count: Limits.maxUnitLabelLength)
        h.aliases = (0..<Limits.maxAliases).map { i in String(repeating: "\(i % 10)", count: TextBound.alias.limit) }
        let w = try Writes.createHabit(h, sealer: sealer)
        guard case .value(.bytes(let envelope))? = w["sealed"] else { Issue.record("no envelope"); return }
        #expect(envelope.count <= 4125)
    }

    @Test func sealingAHabitRemovesItsLegacyPlaintext() throws {
        let legacy = Habit(
            id: "h", document: StoredDocument(id: "h", data: [("name", .string("Old")), ("unit", .string("item"))]),
            opened: nil)
        let w = try Writes.updateHabit(legacy, sealer: sealer)
        #expect(w["name"] == .delete && w["unit"] == .delete && w["linePeriod"] == .delete)
        #expect(try opened(w)["name"] == .string("Old"))
        var locked = legacy
        locked.locked = true
        #expect(throws: WriteRefusal.locked) { try Writes.updateHabit(locked, sealer: sealer) }
    }

    @Test func entriesKeepQuantityWholeAndAmountFine() throws {
        let ws = try everyWrite(uid: "u", sealer: sealer)
        let whole = ws[3]
        let fine = ws[4]
        #expect(whole["quantity"] == .value(.int(2)) && whole["amount"] == nil)
        #expect(fine["quantity"] == .value(.int(1)) && fine["amount"] == .value(.double(0.5)))
        #expect(whole["updatedAt"] == .serverTime)
        let back = Entry(id: "e1", document: stored(whole), opened: try opened(whole))
        #expect(back.quantity == 2 && back.viceID == "h1" && back.content.note == "after lunch")
        #expect(throws: WriteRefusal.badQuantity) {
            try Writes.createEntry(
                id: "x", ownerID: "u", viceID: "h", measure: StoredMeasure(quantity: 0, amount: nil), createdAt: Date(),
                content: EntryContent(JSONObject(), keepRest: true), sealer: sealer)
        }
    }

    @Test func aDayNoteIsTheDaysOneDocument() throws {
        let ws = try everyWrite(uid: "u", sealer: sealer)
        #expect(ws[6].id == "u_2026-12-18" && ws[6]["day"] == .value(.string("2026-12-18")))
        #expect(ws[7].op == .update && ws[7].fields.map(\.name) == ["sealed", "updatedAt"])
        let note = DayNote(id: ws[6].id, document: stored(ws[6]), opened: try opened(ws[6]))
        #expect(note.text == "Long day" && note.day == "2026-12-18")
    }

    @Test func anExtraFieldBreaksTheTable() throws {
        for w in try everyWrite(uid: "u", sealer: sealer) where w.op != .delete {
            let extra = DocumentWrite(collection: w.collection, id: w.id, op: w.op, fields: w.fields + [("extra", .value(.bool(true)))])
            #expect(CollectionTable.violations(extra) == ["extra extra"])
        }
        let missing = DocumentWrite(collection: .vices, id: "h", op: .create, fields: [("ownerID", .value(.string("u")))])
        #expect(CollectionTable.violations(missing).contains("missing sealed"))
    }

    @Test func theKeyRecordIsTheRulesShape() throws {
        let w = try everyWrite(uid: "u", sealer: sealer).last!
        guard case .value(.bytes(let wrapped))? = w["wrapped"], case .value(.string(let id))? = w["keyID"] else {
            Issue.record("bad key record")
            return
        }
        #expect(wrapped.count == 61 && id.utf16.count == 24)
        #expect(KeyRecord(stored(w))?.keyID == key.keyID)
    }

    @Test func timestampsKeepMilliseconds() {
        let d = Date(timeIntervalSince1970: 1_766_000_000.123)
        let t = Timestamp(date: d)
        #expect(t.seconds == 1_766_000_000 && t.nanoseconds == 123_000_000)
        let before = Timestamp(date: Date(timeIntervalSince1970: -0.5))
        #expect(before.seconds == -1 && before.nanoseconds == 500_000_000)
    }
}

@Suite struct KeysOnThisDevice {
    @Test func readsTheFlutterAppsItem() throws {
        let k = JournalKey.generate()
        let r = RecoveryKey.generate()
        // As jsonEncode writes it in lib/crypto/key_store.dart.
        let flutter = #"{"v":1,"key":"\#(k.bytes.base64EncodedString())","recovery":"\#(r.bytes.base64EncodedString())"}"#
        let read = try #require(KeyItem.decode(Data(flutter.utf8), location: .synced))
        #expect(read.journalKey == k && read.recoveryKey == r)
        #expect(KeyItem.encode(journalKey: k, recoveryKey: r) == Data(flutter.utf8))
        let noRecovery = #"{"v":1,"key":"\#(k.bytes.base64EncodedString())","recovery":null}"#
        #expect(KeyItem.decode(Data(noRecovery.utf8), location: .thisDevice)?.recoveryKey == nil)
        #expect(KeyItem.decode(Data(#"{"v":2,"key":"AAAA"}"#.utf8), location: .synced) == nil)
        #expect(KeyItem.account(uid: "abc") == "penchant.journal-key.abc")
        #expect(KeyItem.uid(ofAccount: "penchant.journal-key.abc") == "abc")
        #expect(KeyItem.uid(ofAccount: "something-else") == nil)
    }

    @Test func aDifferentKeyIsNeverSavedOverAStoredOne() throws {
        let store = MemoryJournalKeyStore()
        let k = JournalKey.generate()
        try store.save(uid: "u", journalKey: k, recoveryKey: nil)
        let r = RecoveryKey.generate()
        #expect(try store.save(uid: "u", journalKey: k, recoveryKey: r).recoveryKey == r)
        #expect(try store.save(uid: "u", journalKey: k, recoveryKey: nil).recoveryKey == r)
        #expect(throws: KeyStoreError.conflict) { try store.save(uid: "u", journalKey: .generate(), recoveryKey: nil) }
    }
}

final class MemoryDirectory: KeyDirectory, @unchecked Sendable {
    var records: [String: KeyRecord] = [:]
    var offline = false
    func fetch(uid: String) async throws -> KeyRecord? {
        if offline { throw KeyDirectoryError.unavailable }
        return records[uid]
    }
    func createIfAbsent(uid: String, _ record: KeyRecord) async throws -> KeyRecord {
        if offline { throw KeyDirectoryError.unavailable }
        if let kept = records[uid] { return kept }
        records[uid] = record
        return record
    }
    func replace(uid: String, _ record: KeyRecord, ifKeyID keyID: String) async throws {
        if offline { throw KeyDirectoryError.unavailable }
        guard records[uid]?.keyID == keyID else { throw KeyDirectoryError.changed }
        records[uid] = record
    }
}

@Suite struct KeyResolution {
    @Test func aNewAccountMakesKeysAndPublishesThem() async throws {
        let store = MemoryJournalKeyStore()
        let directory = MemoryDirectory()
        let state = try await KeyResolver(store: store, directory: directory, unpublished: MemoryUnpublishedKeys()).resolve(uid: "u")
        guard case .ready(let stored) = state else { throw KeyStoreError.unreadable }
        #expect(directory.records["u"]?.keyID == stored.journalKey.keyID)
        #expect(stored.recoveryKey != nil)
    }

    @Test func aSecondDeviceWaitsForTheKeyOrTheRecoveryKey() async throws {
        let directory = MemoryDirectory()
        let first = MemoryJournalKeyStore()
        guard case .ready(let original) = try await KeyResolver(store: first, directory: directory, unpublished: MemoryUnpublishedKeys()).resolve(uid: "u")
        else { throw KeyStoreError.unreadable }
        let second = MemoryJournalKeyStore()
        let resolver = KeyResolver(store: second, directory: directory, unpublished: MemoryUnpublishedKeys())
        guard case .needsRecovery(let record, let otherKeyHere) = try await resolver.resolve(uid: "u") else {
            throw KeyStoreError.unreadable
        }
        #expect(!otherKeyHere)
        #expect(try resolver.unlock(uid: "u", record: record, recoveryKey: .generate()) == nil)
        let unlocked = try resolver.unlock(uid: "u", record: record, recoveryKey: original.recoveryKey!)
        #expect(unlocked?.journalKey == original.journalKey)
        #expect(try await resolver.resolve(uid: "u") == .ready(unlocked!))
    }

    @Test func anotherSignInsJournalHereIsNamedBeforeAnEmptyOneIsMade() async throws {
        let store = MemoryJournalKeyStore()
        try store.save(uid: "earlier", journalKey: .generate(), recoveryKey: .generate())
        let directory = MemoryDirectory()
        let resolver = KeyResolver(store: store, directory: directory, unpublished: MemoryUnpublishedKeys())
        #expect(try await resolver.resolve(uid: "new") == .secondAccount(others: ["earlier"]))
        #expect(try directory.records.isEmpty && store.read(uid: "new") == nil)
        guard case .ready = try await resolver.resolve(uid: "new", newJournalConfirmed: true) else {
            throw KeyStoreError.unreadable
        }
    }

    @Test func offlineWithNoKeyIsUnknownAndOfflineWithOneIsReady() async throws {
        let store = MemoryJournalKeyStore()
        let directory = MemoryDirectory()
        directory.offline = true
        #expect(try await KeyResolver(store: store, directory: directory, unpublished: MemoryUnpublishedKeys()).resolve(uid: "u") == .unknown)
        let k = try store.save(uid: "v", journalKey: .generate(), recoveryKey: nil)
        #expect(try await KeyResolver(store: store, directory: directory, unpublished: MemoryUnpublishedKeys()).resolve(uid: "v") == .ready(k))
    }
}

@Suite struct OutboxLines {
    func directory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("outbox-\(UUID().uuidString)")
    }

    @Test func linesSurviveAReopenInOrderAndOnlyUnderTheirKey() throws {
        let dir = directory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let ws = try everyWrite(uid: "u", sealer: sealer)
        let outbox = try Outbox(directory: dir, uid: "u", sealer: sealer)
        let a = try outbox.append(ws[0], action: "habit.add")
        let b = try outbox.append(ws[3], action: "entry.log")
        let reopened = try Outbox(directory: dir, uid: "u", sealer: sealer)
        #expect(reopened.lines() == [a, b])
        let c = try reopened.append(ws[6], action: "note.set")
        #expect(c.sequence > b.sequence)
        reopened.remove(a.sequence)
        #expect(reopened.lines().map(\.action) == ["entry.log", "note.set"])
        // Another uid's or another key's files never open as lines.
        #expect(try Outbox(directory: dir, uid: "other", sealer: sealer).lines().isEmpty)
        #expect(try Outbox(directory: dir, uid: "u", sealer: JournalKey.generate().sealer).lines().isEmpty)
        try reopened.erase()
        #expect(!FileManager.default.fileExists(atPath: dir.path))
    }
}
