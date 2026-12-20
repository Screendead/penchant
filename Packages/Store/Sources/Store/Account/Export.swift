import Foundation

/// The export's names (`history-and-settings.md` section 6.3). The Swift export says "habit" wherever the frozen
/// app's says "vice"; stored field names, backup files and the frozen app's own export keep "vice".
public enum ExportNames {
    /// Old name to new, for CSV headers and JSON keys alike. The note file and the JSON's `note` key print this
    /// table, so a name renamed anywhere in the export is listed here.
    public static let renamed: [(old: String, new: String)] = [
        ("vice", "habit"), ("vice_id", "habit_id"), ("vices", "habits"), ("viceID", "habitID"),
    ]

    /// A frozen-export column or key as this export names it.
    public static func name(_ old: String) -> String { renamed.first { $0.old == old }?.new ?? old }

    public static let noteLine =
        "Columns named vice in exports from older versions of Penchant are named habit here; the data is the same."

    /// `about-this-export.txt`, and the text under the JSON export's top-level `note` key.
    public static var note: String {
        ([noteLine, ""] + renamed.map { "\($0.old) -> \($0.new)" }).joined(separator: "\n") + "\n"
    }

    public static let noteFile = "about-this-export.txt"
}

/// One file of the export. `stem` becomes `penchant-<stem>-<yyyy-MM-dd>.<ext>`, the day in UTC, as the frozen app
/// names them.
public struct ExportFile: Equatable, Sendable {
    public let stem: String
    /// Nil for the JSON file and the note.
    public let header: [String]?
    /// The collection its rows are read from, for the progress line; nil where it has none of its own.
    public let collection: String?

    public init(stem: String, header: [String]?, collection: String?) {
        self.stem = stem
        self.header = header
        self.collection = collection
    }

    public func name(exportedAt: Date) -> String {
        "penchant-\(stem)-\(ExportTable.stamp(exportedAt)).\(header == nil ? "json" : "csv")"
    }
}

/// Every file the export writes, in the order it writes them. One clean header row each; a column added later goes
/// last so older columns keep their places.
public enum ExportTable {
    public static let entries = ExportFile(
        stem: "entries",
        header: [
            "time", "vice", "quantity", "amount", "unit", "vice_id", "entry_id", "triggers", "urge", "note", "time_zone",
            "written_at", "logged_via", "follow_up_question", "follow_up_quote", "follow_up_answer", "own_abv",
            "own_caffeine_mg", "strength_total", "strength_unit", "food", "food_amount", "food_unit", "food_kcal",
            "food_is_usual", "meal_id",
        ].map(ExportNames.name), collection: "activities")

    public static let json = ExportFile(stem: "export", header: nil, collection: nil)

    /// The export owner adds the rest here (day notes, urges, check-ins, moods, training, food, weigh-ins, kitchen,
    /// food spend, meal plans, the household's files), each header passed through `ExportNames.name`.
    public static var files: [ExportFile] { [entries, json] }

    public static func stamp(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}

/// A CSV file written a row at a time, so no file is held in memory (`data-sync-and-sealing.md` section 10).
public final class CSVFileWriter {
    private let handle: FileHandle
    public private(set) var rows = 0

    /// Creates the file with its header row.
    public init(url: URL, header: [String]) throws {
        try Data().write(to: url)
        handle = try FileHandle(forWritingTo: url)
        try handle.write(contentsOf: Data(Self.row(header).utf8))
    }

    public func write(_ cells: [String?]) throws {
        try handle.write(contentsOf: Data(Self.row(cells.map { $0 ?? "" }).utf8))
        rows += 1
    }

    public func close() throws { try handle.close() }

    /// RFC 4180: a cell holding a comma, a quote or a line break is quoted, its quotes doubled; rows end CRLF.
    public static func row(_ cells: [String]) -> String {
        cells.map { cell in
            let c = cell
            guard c.unicodeScalars.contains(where: { $0 == "," || $0 == "\"" || $0 == "\r" || $0 == "\n" }) else { return c }
            return "\"" + c.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }.joined(separator: ",") + "\r\n"
    }
}

/// One step of an export, for the page's one bar and its words: "Writing entries (2 of 5 files)".
public enum ExportEvent: Equatable, Sendable {
    /// `file` counts from 1. `documents` and `photos` are those written so far.
    case writing(collection: String, file: Int, of: Int, documents: Int, photos: Int)
    /// Every file is on disk; these are handed to the share sheet as URLs.
    case ready([URL])
    case failed(ExportFailure)
}

public enum ExportFailure: Error, Equatable, Sendable {
    /// The server could not be read. An export is never made from the cache, which holds only what screens loaded.
    case offline
    case disk
    case failed
}

/// The server's copy as the export reads it: opened documents, a page at a time, never from the cache.
public protocol ExportReading: Sendable {
    /// The person's documents in `collection` after `cursor` (a document id; nil from the start), ordered by id,
    /// sealed fields opened. A document that will not open keeps its envelope.
    func page(of collection: String, after cursor: String?, limit: Int) async throws(ExportFailure) -> [StoredDocument]
}
