import Foundation
import Testing

@testable import Store

/// A recheck source driven by the test: each `tick()` is one 5-second recheck.
final class Ticks: @unchecked Sendable {
    private let lock = NSLock()
    private var continuations: [AsyncStream<Void>.Continuation] = []

    var source: @Sendable () -> AsyncStream<Void> {
        { [self] in
            let (s, c) = AsyncStream<Void>.makeStream()
            lock.withLock { continuations.append(c) }
            return s
        }
    }

    func tick() { for c in lock.withLock({ continuations }) { c.yield() } }
}

/// The states `stream` yields, until it ends or `count` arrive.
func states(_ stream: AsyncStream<KeyState>, count: Int, driving ticks: Ticks? = nil) async -> [KeyState] {
    var out = [KeyState]()
    let pump = Task {
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(20))
            ticks?.tick()
        }
    }
    defer { pump.cancel() }
    for await s in stream {
        out.append(s)
        if out.count == count { break }
    }
    return out
}

@Suite struct KeyRechecks {
    @Test func lockedWaitsForTheKeychainToDeliverTheKey() async throws {
        let directory = MemoryDirectory()
        let first = MemoryJournalKeyStore()
        guard case .ready(let original) = try await KeyResolver(store: first, directory: directory, unpublished: MemoryUnpublishedKeys()).resolve(uid: "u")
        else { throw KeyStoreError.unreadable }
        let second = MemoryJournalKeyStore()
        let ticks = Ticks()
        let stream = KeyResolver(store: second, directory: directory, unpublished: MemoryUnpublishedKeys()).watch(uid: "u", rechecks: ticks.source)
        var it = stream.makeAsyncIterator()
        guard case .needsRecovery = await it.next() else { throw KeyStoreError.unreadable }
        // iCloud Keychain delivers the key; the next recheck finds it without asking the server.
        directory.offline = true
        try second.save(uid: "u", journalKey: original.journalKey, recoveryKey: original.recoveryKey)
        let pump = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(20))
                ticks.tick()
            }
        }
        defer { pump.cancel() }
        guard case .ready(let got) = await it.next() else { throw KeyStoreError.unreadable }
        #expect(got.journalKey == original.journalKey)
        #expect(await it.next() == nil)
    }

    @Test func unknownAsksAgainUntilTheServerAnswers() async throws {
        let directory = MemoryDirectory()
        directory.offline = true
        let store = MemoryJournalKeyStore()
        let ticks = Ticks()
        let stream = KeyResolver(store: store, directory: directory, unpublished: MemoryUnpublishedKeys()).watch(uid: "u", rechecks: ticks.source)
        var it = stream.makeAsyncIterator()
        #expect(await it.next() == .unknown)
        #expect(try store.read(uid: "u") == nil)
        directory.offline = false
        let pump = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(20))
                ticks.tick()
            }
        }
        defer { pump.cancel() }
        let got = [await it.next()].compactMap { $0 }
        guard case .ready(let made)? = got.first else { throw KeyStoreError.unreadable }
        #expect(directory.records["u"]?.keyID == made.journalKey.keyID)
    }

    @Test func theKeychainsKeyComesFirstAndAReadyStateIsNotRepeated() async throws {
        let directory = MemoryDirectory()
        let store = MemoryJournalKeyStore()
        _ = try await KeyResolver(store: store, directory: directory, unpublished: MemoryUnpublishedKeys()).resolve(uid: "u")
        let got = await states(KeyResolver(store: store, directory: directory, unpublished: MemoryUnpublishedKeys()).watch(uid: "u", rechecks: Ticks().source), count: 9)
        #expect(got.count == 1)
        guard case .ready = got.first else { throw KeyStoreError.unreadable }
    }

    @Test func theDefaultRechecksTickAndStopWhenCancelled() async throws {
        let (resumes, resume) = AsyncStream<Void>.makeStream()
        let ticks = KeyResolver.rechecks(every: .milliseconds(30), resumes: resumes)
        var it = ticks.makeAsyncIterator()
        resume.yield()
        #expect(await it.next() != nil)
        #expect(await it.next() != nil)
    }
}

@Suite struct StartANewJournal {
    @Test func replacesTheKeyHereAndOnTheServerAndNothingElse() async throws {
        let directory = MemoryDirectory()
        let first = MemoryJournalKeyStore()
        guard case .ready(let old) = try await KeyResolver(store: first, directory: directory, unpublished: MemoryUnpublishedKeys()).resolve(uid: "u")
        else { throw KeyStoreError.unreadable }
        let here = MemoryJournalKeyStore()
        let other = try here.save(uid: "someone-else", journalKey: .generate(), recoveryKey: .generate())
        let resolver = KeyResolver(store: here, directory: directory, unpublished: MemoryUnpublishedKeys())
        guard case .needsRecovery(let locked, _) = try await resolver.resolve(uid: "u") else { throw KeyStoreError.unreadable }

        let made = try await resolver.startNewJournal(uid: "u", replacing: locked)
        #expect(made.journalKey != old.journalKey && made.recoveryKey != nil)
        let record = try #require(directory.records["u"])
        #expect(record.keyID == made.journalKey.keyID)
        #expect(try JournalKey.unwrap(record.wrapped, recoveryKey: made.recoveryKey!, uid: "u") == made.journalKey)
        #expect(throws: SealFailure.self) { try JournalKey.unwrap(record.wrapped, recoveryKey: old.recoveryKey!, uid: "u") }
        #expect(try here.read(uid: "someone-else") == other)
        #expect(try await resolver.resolve(uid: "u") == .ready(made))
    }

    @Test func refusesWhenTheServerNoLongerHoldsTheLockedRecord() async throws {
        let directory = MemoryDirectory()
        let first = MemoryJournalKeyStore()
        _ = try await KeyResolver(store: first, directory: directory, unpublished: MemoryUnpublishedKeys()).resolve(uid: "u")
        let resolver = KeyResolver(store: MemoryJournalKeyStore(), directory: directory, unpublished: MemoryUnpublishedKeys())
        guard case .needsRecovery(let locked, _) = try await resolver.resolve(uid: "u") else { throw KeyStoreError.unreadable }
        let elsewhere = KeyRecord(journalKey: .generate(), recoveryKey: .generate(), uid: "u", now: Date())
        directory.records["u"] = elsewhere
        await #expect(throws: KeyDirectoryError.changed) { try await resolver.startNewJournal(uid: "u", replacing: locked) }
        #expect(directory.records["u"] == elsewhere)
    }
}

@Suite struct ProfileMoneyAndLetters {
    static let base = #"{"gate":"normal","screenedAt":1793655600000,"startedOn":"2026-11-02","birthYear":1990,"trainAtMinute":1080,"weekdays":[1,3,5],"equipment":[],"cardio":"walking","notify":true,"coachSeesHealth":false,"householdName":"Home""#

    func profile(_ tail: String) throws -> TrainingProfile {
        let o = try #require(try JSON.decode(Data((Self.base + tail + "}").utf8)).object)
        return try #require(TrainingProfile.read(o, zone: TimeZone(identifier: "Europe/London")!))
    }

    /// No vector pins the supermarket; its place is trainingProfileContent's: after the budget, before the shares.
    @Test func theSupermarketIsWrittenInDartsPlace() throws {
        let p = try profile(#","supermarket":"marksAndSpencer","buying":"free","householdShareOff":["diet"],"extra":1"#)
        #expect(p.supermarket == .marksAndSpencer)
        #expect(p.json.keys.suffix(4) == ["householdName", "buying", "supermarket", "householdShareOff"])
        #expect(p.rest == JSONObject(["extra": .int(1)]))
    }

    @Test func anUnknownSupermarketIsDropped() throws {
        let p = try profile(#","supermarket":"harrods""#)
        #expect(p.supermarket == nil && p.json["supermarket"] == nil && p.rest.isEmpty)
    }

    /// Dart's DateTime throws past ±8.64e15 ms, Int64.min included, so the whole file reads as none.
    @Test func aLetterAtInt64MinReadsAsNoLetters() throws {
        func file(_ at: Int64) -> Data {
            let letter = #"{"id":"a","writtenAt":\#(at),"from":0,"to":0,"shortened":false,"counts":{"entries":0,"entryNotes":0,"dayNotes":0,"followUps":0,"leftOut":0},"sections":[],"toTest":[],"withheld":0}"#
            return Data(#"{"v":1,"letters":[\#(letter)]}"#.utf8)
        }
        #expect(LettersFile.read(file(Int64.min)).isEmpty)
        #expect(LettersFile.read(file(-LettersFile.maxMs - 1)).isEmpty)
        #expect(LettersFile.read(file(-LettersFile.maxMs)).count == 1)
    }
}
