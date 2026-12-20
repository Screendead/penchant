import Foundation
import Store

/// State only: names, counts, dates, switches and codes. Nothing a person wrote.
enum StateSections {
    @MainActor static let all: [DiagSection] = [
        DiagSection(id: "build", collect: build),
        DiagSection(id: "settings", collect: { try settings($0, full: false) }),
        DiagSection(id: "collections", collect: collections),
        DiagSection(id: "sealing", collect: sealing),
        DiagSection(id: "events", collect: { $0.log }),
    ]

    @MainActor static func build(_ c: DiagContext) throws -> JSONValue {
        #if DEBUG
            let configuration = "debug"
        #else
            let configuration = "release"
        #endif
        return .object(
            JSONObject([
                "app": .string("swift"), "configuration": .string(configuration), "build": .string(c.build),
                "launch": .string(c.run), "logFile": .int(Int64(DiagLogFile.version)),
            ]))
    }

    /// Every key in the app's own defaults, a uid in a key as `<uid>`. State only gives booleans and numbers as they
    /// are and the rest as a kind and a size: `text(12)`, `bytes(40)`, `list(3)`, `map(2)`.
    @MainActor static func settings(_ c: DiagContext, full: Bool) throws -> JSONValue {
        guard let domain = c.domain, let stored = c.defaults.persistentDomain(forName: domain) else {
            return .object(JSONObject())
        }
        var out = JSONObject()
        for key in stored.keys.sorted() {
            let shown = c.journal.map { key.replacingOccurrences(of: $0.uid, with: "<uid>") } ?? key
            out[shown] = setting(stored[key]!, full: full)
        }
        return .object(out)
    }

    static func setting(_ value: Any, full: Bool) -> JSONValue {
        switch value {
        case let n as NSNumber where CFGetTypeID(n) == CFBooleanGetTypeID(): .bool(n.boolValue)
        case let n as NSNumber where CFNumberIsFloatType(n): .double(n.doubleValue)
        case let n as NSNumber: .int(n.int64Value)
        case let s as String: full ? .string(s) : .string("text(\(s.count))")
        case let d as Data: full ? .object(JSONObject(["$bytes": .string(d.base64EncodedString())])) : .string("bytes(\(d.count))")
        case let d as Date: .int(Int64((d.timeIntervalSince1970 * 1000).rounded()))
        case let a as [Any]: full ? .array(a.map { setting($0, full: true) }) : .string("list(\(a.count))")
        case let m as [String: Any]:
            full
                ? .object(JSONObject(entries: m.keys.sorted().map { ($0, setting(m[$0]!, full: true)) }))
                : .string("map(\(m.count))")
        default: .string("other")
        }
    }

    /// What this phone holds of each collection: how many, and the first and last `createdAt`. Entries and the
    /// born-sealed collections hold the loaded window, not the whole journal.
    @MainActor static func collections(_ c: DiagContext) throws -> JSONValue {
        guard let journal = c.journal else { return .null }
        var out = JSONObject()
        out["vices"] = held(journal.habits.map(\.createdAt), locked: journal.habits.count(where: \.locked))
        out["activities"] = held(journal.entries.map(\.createdAt), locked: journal.entries.count(where: \.locked))
        out["dayNotes"] = held(journal.dayNotes.map(\.createdAt), locked: journal.dayNotes.count(where: \.locked))
        for collection in journal.records.keys.sorted(by: { $0.rawValue < $1.rawValue }) {
            let records = journal.records[collection] ?? []
            out[collection.rawValue] = held(records.map(\.createdAt), locked: records.count(where: \.locked))
        }
        return .object(out)
    }

    static func held(_ times: [Timestamp], locked: Int) -> JSONValue {
        let ms = times.map { $0.seconds * 1000 + $0.nanoseconds / 1_000_000 }
        var o = JSONObject(["held": .int(Int64(times.count)), "locked": .int(Int64(locked))])
        if let first = ms.min(), let last = ms.max() {
            o["first"] = .int(first)
            o["last"] = .int(last)
        }
        return .object(o)
    }

    /// Whether a journal is open (its key loaded) and the sealed device files' names.
    @MainActor static func sealing(_ c: DiagContext) throws -> JSONValue {
        guard let journal = c.journal else { return .object(JSONObject(["journalOpen": .bool(false)])) }
        var o = JSONObject(["journalOpen": .bool(true)])
        if let directory = journal.deviceFile(DiagLogFile.name)?.url.deletingLastPathComponent() {
            let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path(percentEncoded: false))) ?? []
            o["deviceFiles"] = .array(names.sorted().map(JSONValue.string))
        }
        return .object(o)
    }
}
