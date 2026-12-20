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
}
