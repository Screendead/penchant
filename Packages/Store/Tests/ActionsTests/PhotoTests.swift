import Foundation
import Store
import Testing

@testable import Actions

// The photos sent to the coach: each kept once, sealed as the older app reads it, and gone from every place when deleted.

private let jpeg = Data([0xFF, 0xD8, 0xFF, 0xE0]) + Data(repeating: 7, count: 900)

private func fresh() -> (MemoryJournal, ActionRunner) {
    let j = MemoryJournal(sealer: World.sealer, now: World.now)
    return (j, ActionRunner(journal: j, sealer: World.sealer))
}

@Test func aPhotoIsKeptListedNotedAndDeleted() async throws {
    let (j, run) = fresh()
    let ctx = World.ctx(via: .coach)
    #expect(try await run.run(PhotoAdd.self, .init(photos: [.init(doc: "one", jpeg: jpeg), .init(doc: "two", jpeg: jpeg)]), ctx: ctx).outcome == .applied)
    let kept = try #require(await j.stored(.coachPhotos, "one"))
    #expect(Set(kept.data.map(\.key)) == ["sealed", "ownerID", "createdAt"])
    #expect(PhotoRead.open(kept, sealer: World.sealer) == .jpeg(jpeg))
    #expect(PhotoRead.open(kept, sealer: World.otherKey) == .locked)
    #expect(PhotoRead.open(nil, sealer: World.sealer) == .gone)

    for _ in 0..<2 { _ = try await run.run(PhotoList.self, .init(docs: ["one", "two"], at: World.now), ctx: ctx) }
    #expect(try await PlanRules.state(in: j).album.map(\.id) == ["f1", "f2"])
    #expect(try await PlanRules.state(in: j).nextPhoto == 3)

    let noted = try await run.run(PhotoNote.self, .init(photo: "f2", kind: "label", note: " Granola, back label "), ctx: ctx)
    #expect(noted.outcome == .applied && noted.undo == nil)
    #expect(try await PlanRules.state(in: j).photo(doc: "two")?.note == "Granola, back label")

    #expect(try await run.run(PhotoDelete.self, .init(photo: "f1"), ctx: ctx).outcome == .needsConfirm)
    #expect(try await run.run(PhotoDelete.self, .init(photo: "f1"), ctx: ctx, confirmed: true).undo == nil)
    #expect(await j.stored(.coachPhotos, "one") == nil)
    #expect(try await PlanRules.state(in: j).album.map(\.id) == ["f2"])
    // One the album dropped long ago goes by its document.
    #expect(try await run.run(PhotoDelete.self, .init(photo: "two"), ctx: ctx, confirmed: true).outcome == .applied)
    _ = try await run.run(PhotoList.self, .init(docs: ["three"], at: World.now), ctx: ctx)
    #expect(try await PlanRules.state(in: j).album.map(\.id) == ["f3"], "an id is never given twice")
}

@Test func whatIsNoPictureOrTooLargeIsNotKept() async throws {
    let (_, run) = fresh()
    for bytes in [Data("text".utf8), jpeg + Data(count: CoachPhotoFile.maxBytes)] {
        let r = try await run.run(PhotoAdd.self, .init(photos: [.init(doc: "one", jpeg: bytes)]), ctx: World.ctx(via: .coach))
        guard case .refused = r.outcome else { Issue.record("kept \(bytes.count) bytes"); continue }
    }
}

/// The older app keeps up to 520,000 bytes; the rules' largest envelope holds one.
@Test func thePhotosOfTheOlderAppOpen() throws {
    let large = Data([0xFF, 0xD8, 0xFF, 0xE1]) + Data(repeating: 9, count: CoachPhotoFile.maxBytes - 4)
    let envelope = World.sealer.sealFile(large, context: "coachPhotos/theirs")
    #expect(envelope.count == 524_288 + 29)
    #expect(PhotoRead.open(StoredDocument(id: "theirs", data: [("sealed", .bytes(envelope))]), sealer: World.sealer) == .jpeg(large))
}

@Test func theAlbumDropsItsOldestAndNoIdComesBack() {
    var s = CoachState()
    for n in 1...305 { s.addPhoto(doc: "doc\(n)", atMs: 1) }
    #expect(s.album.count == 300 && s.album.first?.id == "f6" && s.nextPhoto == 306)
    for i in s.album.indices { s.album[i].note = String(repeating: "n", count: 120) }
    s.addPhoto(doc: "last", atMs: 1)
    #expect(s.album.last?.id == "f306" && s.album.count < 300 && s.album.count > 200, "40 KiB of it")
}
