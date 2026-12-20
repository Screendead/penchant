import Foundation
import Store
import Testing

@testable import Engine

/// The server's copy held in memory, paged by id as Firestore pages it.
struct FakeExportReader: ExportReading {
    var collections: [String: [ExportDocument]] = [:]
    var household: ExportHousehold?
    var offline = false
    var offlineAfterCounts = false

    func count(_ collection: String) async throws(ExportFailure) -> Int {
        if offline { throw .offline }
        return collections[collection]?.count ?? 0
    }

    func page(of collection: String, after cursor: String?, limit: Int) async throws(ExportFailure) -> [ExportDocument] {
        if offline || offlineAfterCounts { throw .offline }
        let sorted = (collections[collection] ?? []).sorted { $0.id < $1.id }
        return Array(sorted.filter { cursor == nil || $0.id > cursor! }.prefix(limit))
    }

    func household() async throws(ExportFailure) -> ExportHousehold? { household }
}

@Suite struct ExportRunTests {
    // 2026-12-20T09:00:00Z
    static let at = Date(timeIntervalSince1970: 1_797_757_200)

    static func doc(_ id: String, _ fields: StoredFields, opened: JSONObject? = nil) -> ExportDocument {
        ExportDocument(document: StoredDocument(id: id, data: fields), opened: opened)
    }

    static let coffee = doc(
        "h1",
        [
            ("ownerID", .string("u")), ("createdAt", .timestamp(seconds: 1_797_000_000, nanoseconds: 0)),
            ("archived", .bool(false)), ("sealed", .bytes(Data([1]))),
        ],
        opened: JSONObject([
            "name": .string("Coffee"), "unit": .string("item"), "unitLabel": .string("cups"), "unitSingular": .string("cup"),
            "strengthUnit": .string("mg"), "caffeineMg": .double(95),
        ]))

    static let entry = doc(
        "e1",
        [
            ("viceID", .string("h1")), ("quantity", .int(2)), ("ownerID", .string("u")),
            ("createdAt", .timestamp(seconds: 1_797_757_200, nanoseconds: 5_000_000)), ("sealed", .bytes(Data([1]))),
        ],
        opened: JSONObject(["triggers": .array([.string("work")]), "note": .string("after a meeting, tired"), "zone": .string("Europe/London")]))

    static func run(_ reader: FakeExportReader, folder: URL) async -> [ExportEvent] {
        var events: [ExportEvent] = []
        let stream = ExportRun(reader: reader, folder: folder, exportedAt: at, zone: TimeZone(identifier: "UTC")!) { _ in "Calm" }
            .run()
        for await e in stream { events.append(e) }
        return events
    }

    static func folder() -> URL { FileManager.default.temporaryDirectory.appending(path: "export-test-\(UUID().uuidString)") }

    @Test func writesTheEntriesAsTheFrozenAppDoesWithHabitWords() async throws {
        let folder = Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let reader = FakeExportReader(collections: ["vices": [Self.coffee], "activities": [Self.entry]])
        let events = await Self.run(reader, folder: folder)
        guard case .ready(let urls)? = events.last else { Issue.record("\(events)"); return }
        #expect(urls.map(\.lastPathComponent) == [
            "about-this-export.txt", "penchant-export-2026-12-20.json", "penchant-entries-2026-12-20.csv",
        ])
        #expect(events.first == .writing(collection: "activities", file: 2, of: 3, documents: 0, photos: 0))
        let csv = try String(contentsOf: urls[2], encoding: .utf8)
        let lines = csv.components(separatedBy: "\r\n")
        #expect(lines[0].hasPrefix("time,habit,quantity,amount,unit,habit_id,entry_id,triggers,urge,note,time_zone"))
        #expect(lines[1].hasPrefix("2026-12-20T09:00:00.005Z,Coffee,2,,cups,h1,e1,work,,\"after a meeting, tired\",Europe/London,"))
        #expect(lines[1].contains(",190.0,mg,"))
    }

    @Test func theJSONSaysHabitAndCarriesTheNote() async throws {
        let folder = Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let reader = FakeExportReader(collections: ["vices": [Self.coffee], "activities": [Self.entry]])
        let events = await Self.run(reader, folder: folder)
        guard case .ready(let urls)? = events.last else { Issue.record("\(events)"); return }
        let data = try Data(contentsOf: urls[1])
        let json = try #require(try JSON.decode(data).object)
        #expect(json["note"]?.string == ExportNames.note)
        #expect(json["exportedAt"]?.string == "2026-12-20T09:00:00.000Z")
        #expect(json["habits"]?.array?.first?.object?["name"]?.string == "Coffee")
        #expect(json["activities"]?.array?.first?.object?["habitID"]?.string == "h1")
        func keys(_ v: JSONValue) -> [String] {
            switch v {
            case .object(let o): o.entries.flatMap { [$0.key] + keys($0.value) }
            case .array(let a): a.flatMap(keys)
            default: []
            }
        }
        #expect(keys(.object(json)).allSatisfy { !$0.lowercased().contains("vice") })
        #expect(Set(json.entries.map(\.key)).isSuperset(of: Set(ExportTable.read.map(ExportNames.name))))
        #expect(try String(contentsOf: urls[0], encoding: .utf8) == ExportNames.note)
    }

    @Test func anEmptyCollectionWritesNoFileAndPagesAreFollowed() async throws {
        let folder = Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let notes = (0..<1201).map { i in
            Self.doc(String(format: "n%05d", i), [("ownerID", .string("u")), ("day", .string("2026-12-01")), ("text", .string("n\(i)"))])
        }
        let reader = FakeExportReader(collections: ["dayNotes": notes])
        let events = await Self.run(reader, folder: folder)
        guard case .ready(let urls)? = events.last else { Issue.record("\(events)"); return }
        #expect(urls.map(\.lastPathComponent).contains("penchant-day-notes-2026-12-20.csv"))
        #expect(!urls.map(\.lastPathComponent).contains("penchant-urges-2026-12-20.csv"))
        let csv = try String(contentsOf: urls.first { $0.lastPathComponent.contains("day-notes") }!, encoding: .utf8)
        #expect(csv.components(separatedBy: "\r\n").count == 1203)
    }

    @Test func markedDatesHaveTheirOwnFileAndCallsGoInTheJSON() async throws {
        let folder = Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let stored: StoredFields = [("ownerID", .string("u")), ("createdAt", .timestamp(seconds: 1_797_000_000, nanoseconds: 0))]
        let markers = [
            Self.doc("m2", stored, opened: JSONObject(["v": .int(1), "day": .string("2026-07-20"), "name": .string("New job, in town")])),
            Self.doc("m1", stored, opened: JSONObject(["v": .int(1), "day": .string("2026-03-02"), "name": .string("Moved"), "habit": .string("h1")])),
        ]
        let week = Self.doc("u_2026-12-14", stored, opened: WeekCalls(week: DayKey(year: 2026, month: 12, day: 14)!, guesses: []).content)
        let reader = FakeExportReader(collections: ["vices": [Self.coffee], "dateMarkers": markers, "calls": [week]])
        let events = await Self.run(reader, folder: folder)
        guard case .ready(let urls)? = events.last else { Issue.record("\(events)"); return }
        let file = try #require(urls.first { $0.lastPathComponent == "penchant-marked-dates-2026-12-20.csv" })
        #expect(
            try String(contentsOf: file, encoding: .utf8)
                == "day,name,habit,habit_id\r\n2026-03-02,Moved,Coffee,h1\r\n2026-07-20,\"New job, in town\",,\r\n")
        #expect(!urls.map(\.lastPathComponent).contains { $0.contains("calls") })
        let json = try String(contentsOf: try #require(urls.first { $0.pathExtension == "json" }), encoding: .utf8)
        #expect(json.contains("\"calls\"") && json.contains("2026-12-14"))
    }

    @Test func offlineFailsAndLeavesNoFile() async {
        for reader in [FakeExportReader(offline: true), FakeExportReader(collections: ["vices": [Self.coffee]], offlineAfterCounts: true)] {
            let folder = Self.folder()
            let events = await Self.run(reader, folder: folder)
            #expect(events.last == .failed(.offline))
            #expect(!FileManager.default.fileExists(atPath: folder.path))
        }
    }

    @Test func photosAreFilesOfTheirOwn() async throws {
        let folder = Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let photo = ExportDocument(
            document: StoredDocument(
                id: "p1",
                data: [("ownerID", .string("u")), ("createdAt", .timestamp(seconds: 1_797_757_200, nanoseconds: 0)), ("sealed", .bytes(Data([1])))]),
            opened: nil, photo: Data([0xFF, 0xD8]))
        let events = await Self.run(FakeExportReader(collections: ["coachPhotos": [photo]]), folder: folder)
        guard case .ready(let urls)? = events.last else { Issue.record("\(events)"); return }
        let jpg = try #require(urls.first { $0.lastPathComponent == "penchant-photo-2026-12-20-p1.jpg" })
        #expect(try Data(contentsOf: jpg) == Data([0xFF, 0xD8]))
        let json = try #require(try JSON.decode(Data(contentsOf: urls[1])).object)
        #expect(json["coachPhotos"]?.array?.first?.object?["sealed"] == nil)
    }

    @Test func cellsReadAsDartWritesThem() {
        #expect(ExportCells.iso(ms: 1_797_757_200_000) == "2026-12-20T09:00:00.000Z")
        #expect(ExportCells.iso(ms: -1) == "1969-12-31T23:59:59.999Z")
        #expect(ExportCells.number(2) == "2")
        #expect(ExportCells.number(2.5) == "2.5")
        #expect(ExportCells.dart(2) == "2.0")
        #expect(ExportCells.local16(ms: 1_797_757_200_000, zone: TimeZone(identifier: "Europe/Paris")!) == "2026-12-20T10:00")
    }
}
