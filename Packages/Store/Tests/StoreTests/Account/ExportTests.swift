import Foundation
import Testing

@testable import Store

@Suite struct ExportTests {
    @Test func noHeaderSaysVice() {
        for file in ExportTable.files {
            for column in file.header ?? [] {
                #expect(!column.lowercased().contains("vice"), "\(file.stem): \(column)")
            }
        }
        #expect(ExportTable.entries.header?.prefix(6) == ["time", "habit", "quantity", "amount", "unit", "habit_id"])
    }

    @Test func everyRenamedNameIsInTheNote() {
        for (old, new) in ExportNames.renamed {
            #expect(old.lowercased().contains("vice"))
            #expect(!new.lowercased().contains("vice"))
            #expect(ExportNames.note.contains("\(old) -> \(new)"))
            #expect(ExportNames.name(old) == new)
        }
        #expect(ExportNames.note.hasPrefix(ExportNames.noteLine))
        #expect(ExportNames.name("quantity") == "quantity")
    }

    @Test func filesAreNamedAsTheFrozenAppNamesThem() {
        let at = Date(timeIntervalSince1970: 1_797_724_800)
        #expect(ExportTable.entries.name(exportedAt: at) == "penchant-entries-2026-12-20.csv")
        #expect(ExportTable.json.name(exportedAt: at) == "penchant-export-2026-12-20.json")
    }

    @Test func rowsAreQuotedOnlyWhereTheyMustBe() {
        #expect(CSVFileWriter.row(["a", "b c", ""]) == "a,b c,\r\n")
        #expect(CSVFileWriter.row(["a,b", "say \"hi\"", "two\nlines"]) == "\"a,b\",\"say \"\"hi\"\"\",\"two\nlines\"\r\n")
    }

    @Test func aFileIsWrittenARowAtATime() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "export-\(UUID().uuidString).csv")
        defer { try? FileManager.default.removeItem(at: url) }
        let writer = try CSVFileWriter(url: url, header: ["time", "habit"])
        try writer.write(["2026-12-20T09:00:00Z", "Coffee"])
        try writer.write(["2026-12-20T10:00:00Z", nil])
        try writer.close()
        #expect(writer.rows == 2)
        #expect(try String(contentsOf: url, encoding: .utf8) == "time,habit\r\n2026-12-20T09:00:00Z,Coffee\r\n2026-12-20T10:00:00Z,\r\n")
    }

    @Test func everySweptCollectionIsExported() {
        #expect(Set(ExportTable.read) == Set(EraseTable.ownedCollections))
        #expect(ExportTable.read.prefix(3) == ["vices", "meals", "activities"])
        for file in ExportTable.files where file.header != nil && file.collection != "household" {
            #expect(ExportTable.read.contains(file.collection ?? ""), "\(file.stem)")
        }
    }

    @Test func anOpenedDocumentShowsItsFieldsAndAClosedOneItsEnvelope() throws {
        let sealer = try Sealer(key: Data(repeating: 7, count: 32))
        let opened = try sealer.sealFields(JSONObject(["text": .string("hi")]), context: "dayNotes/d1")
        let doc = StoredDocument(id: "d1", data: [("ownerID", .string("u")), ("sealed", .bytes(opened))])
        let read = ExportOpen.open("dayNotes", doc, sealer: sealer)
        #expect(read.opened?["text"]?.string == "hi")
        #expect(read.fields.map(\.key) == ["ownerID", "text"])
        let moved = ExportOpen.open("dayNotes", StoredDocument(id: "d2", data: doc.data), sealer: sealer)
        #expect(moved.opened == nil)
        #expect(moved.fields.map(\.key) == ["ownerID", "sealed"])
        let photo = sealer.sealFile(Data([1, 2, 3]), context: "coachPhotos/p1")
        let p = ExportOpen.open("coachPhotos", StoredDocument(id: "p1", data: [("sealed", .bytes(photo))]), sealer: sealer)
        #expect(p.photo == Data([1, 2, 3]))
        #expect(p.fields.isEmpty)
    }
}
