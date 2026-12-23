import Foundation
import Testing

@testable import Wire

@Suite struct SurfacesTests {
    private func files() -> SurfaceFiles {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return SurfaceFiles(directory: dir)
    }

    @Test func aRequestSentTwiceWaitsOnce() {
        let files = files()
        let first = ActionRequest.log(habitId: "wine", at: Date(timeIntervalSince1970: 100), via: .widget)
        let second = ActionRequest.log(habitId: "coffee", at: Date(timeIntervalSince1970: 50), via: .control)
        files.appendHandoff(first)
        files.appendHandoff(first)
        files.appendHandoff(second)
        files.appendHandoff(first.undone(at: Date(timeIntervalSince1970: 101)))
        #expect(files.drainHandoff().map(\.id) == [second.id, first.id, first.undone().id])
        #expect(files.handoff().isEmpty)
    }

    @Test func aLineThisBuildCannotReadIsDropped() throws {
        let files = files()
        let good = ActionRequest.log(habitId: "wine", via: .siri)
        let raw = "[{\"kind\":\"mood.log\",\"requestId\":\"x\"},\(String(data: try JSONEncoder().encode(good), encoding: .utf8)!)]"
        try Data(raw.utf8).write(to: files.directory!.appendingPathComponent(SurfaceFiles.handoffName))
        #expect(files.handoff() == [good])
    }

    @Test func mintedIdsAreFirestoreShaped() {
        let id = ActionRequest.mintID()
        #expect(id.count == 20)
        #expect(WatchMessage.validID(id))
    }

    @Test func stateRoundTripsAndNoGroupIsQuiet() {
        let files = files()
        let state = SurfaceState(
            theme: "terminal", next: NextNeed(kind: "checkIn", words: "Check-in", more: 2),
            checkIn: DueCheckIn(id: "p1", promptedAt: 10, closesAt: 20), lastLog: LastLog(requestId: "r", habitId: "h", at: 5))
        #expect(files.write(state))
        #expect(!files.write(state))
        #expect(files.state() == state)
        let none = SurfaceFiles(directory: nil)
        #expect(!none.write(state))
        #expect(none.state() == nil)
        #expect(none.drainHandoff().isEmpty)
    }

    /// Bytes that differed each time once reloaded every widget at every change to the journal.
    @Test func anUnchangedSnapshotIsNotWrittenTwice() {
        let files = files()
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func snapshot() -> WidgetSnapshot {
            .build(
                uid: "u",
                habits: ["Coffee", "Wine", "Vape"].map {
                    .init(id: $0, name: $0, unitOne: "time", unitOther: "times", createdAt: now, archived: false, locked: false)
                }, entries: [.init(viceID: "Wine", measure: 1, at: now)], today: now, calendar: Calendar(identifier: .gregorian))
        }
        #expect(files.write(snapshot()))
        for _ in 0..<5 { #expect(!files.write(snapshot())) }
    }

    @Test func watchExtrasRideBesideTheContext() {
        let extras = WatchExtras(caps: [WatchExtras.checkInCap], checkIn: DueCheckIn(id: "p1", promptedAt: 10, closesAt: 20), theme: "neon")
        var context = WatchContext(uid: "u", day: "2026-12-19", habits: [], received: []).dictionary
        context.merge(extras.dictionary) { old, _ in old }
        #expect(WatchExtras(dictionary: context) == extras)
        #expect(WatchContext(dictionary: context) != nil)
        #expect(WatchExtras(dictionary: [:]) == WatchExtras())
    }

    @Test func aCheckInAnswerOutsideTheScaleIsRefused() {
        let answer = WatchCheckInAnswer(id: "p1", uid: "u", answer: 3, at: 12)
        #expect(WatchCheckInAnswer(dictionary: answer.dictionary) == answer)
        var bad = answer.dictionary
        bad["answer"] = 6
        #expect(WatchCheckInAnswer(dictionary: bad) == nil)
        #expect(WatchMessage(dictionary: answer.dictionary) == nil)
    }
}

/// A state file the previous build wrote, before the streak, owed count and Need's tap, still reads.
@Suite struct SurfaceStateCompatibilityTests {
    @Test func anOlderStateFileStillReads() throws {
        let old = Data(#"{"version":1,"theme":"neon","next":{"kind":"checkIn","words":"Check-in","more":0}}"#.utf8)
        let state = try JSONDecoder().decode(SurfaceState.self, from: old)
        #expect(state == SurfaceState(theme: "neon", next: NextNeed(kind: "checkIn", words: "Check-in")))
        #expect(state.weekStreak == nil && state.owed == nil && state.next?.tap == nil)
    }

    @Test func theNewFieldsRoundTrip() throws {
        let state = SurfaceState(
            next: NextNeed(kind: "todaysSession", words: "Session at 18:00", subject: "spec-1", day: "2026-12-19", tap: "session.logWithoutPlayer"),
            weekStreak: 3, owed: 1)
        #expect(try JSONDecoder().decode(SurfaceState.self, from: try JSONEncoder().encode(state)) == state)
    }
}
