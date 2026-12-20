import Foundation
import Store

/// The JSON export written as it is read: one top-level object, each collection an array with a document a line, so
/// no collection is held whole in memory.
final class ExportJSONWriter {
    private let handle: FileHandle
    private var firstKey = true
    private var firstElement = true

    init(url: URL) throws {
        try Data().write(to: url)
        handle = try FileHandle(forWritingTo: url)
        try put("{")
    }

    func key(_ key: String, _ value: JSONValue) throws {
        try put((firstKey ? "\n  " : ",\n  ") + Self.text(.string(key)) + ": " + Self.text(value))
        firstKey = false
    }

    func beginArray(_ key: String) throws {
        try put((firstKey ? "\n  " : ",\n  ") + Self.text(.string(key)) + ": [")
        firstKey = false
        firstElement = true
    }

    func element(_ value: JSONValue) throws {
        try put((firstElement ? "\n    " : ",\n    ") + Self.text(value))
        firstElement = false
    }

    func endArray() throws { try put(firstElement ? "]" : "\n  ]") }

    func close() throws {
        try put("\n}\n")
        try handle.close()
    }

    private func put(_ s: String) throws { try handle.write(contentsOf: Data(s.utf8)) }

    static func text(_ v: JSONValue) -> String { String(decoding: JSON.encode(v), as: UTF8.self) }

    /// A JSON array a value a line, for the household's small files.
    static func lines(_ values: [JSONValue]) -> Data {
        let body = values.map { "  " + text($0) }.joined(separator: ",\n")
        return Data((values.isEmpty ? "[]\n" : "[\n" + body + "\n]\n").utf8)
    }
}

extension ExportDocument {
    /// Every field, unknown ones included, so nothing logged is lost; names holding "vice" renamed.
    var exportJSON: JSONObject {
        var o = JSONObject(["id": .string(id)])
        for (k, v) in fields {
            switch v {
            case .stored(let s): o[ExportNames.name(k)] = ExportCells.plain(s)
            case .json(let j): o[ExportNames.name(k)] = j
            }
        }
        return o
    }
}
