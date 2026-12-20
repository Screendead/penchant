import Foundation
import Store

/// What a section reads from.
@MainActor struct DiagContext {
    /// Nil before a journal opens: the sections that read it hold null.
    let journal: JournalModel?
    /// The log as its file holds it.
    let log: JSONValue
    let run: String
    let build: String
    let now: Date
    var defaults: UserDefaults = .standard
    var domain: String? = Bundle.main.bundleIdentifier
}

/// One part of a debug bundle. An id the frozen app also writes keeps its meaning, so `tools/debug-bundle/` reads
/// both; a Full section's id starts `full.` (`DiagBundle.allowed`).
struct DiagSection {
    let id: String
    let collect: @MainActor (DiagContext) throws -> JSONValue
}

enum DiagSections {
    /// The one registry: a new section joins here.
    @MainActor static var all: [DiagSection] { StateSections.all + FullSections.all }

    /// Only the sections `scope` carries are read. A section that throws holds `{"error": <type>}`, never the
    /// message, and the rest still go.
    @MainActor static func collect(_ scope: DiagScope, _ context: DiagContext, sections: [DiagSection]? = nil)
        -> JSONObject
    {
        var out = JSONObject()
        for section in sections ?? all where DiagBundle.allowed(sectionID: section.id, in: scope) {
            do {
                out[section.id] = try section.collect(context)
            } catch {
                out[section.id] = .object(JSONObject(["error": .string(String(describing: type(of: error)))]))
            }
        }
        return out
    }

    /// `penchant-debug-<build>-<yyyymmdd-hhmm>-<scope>.json` in local time, as the frozen app names it, which its
    /// `.gitignore` refuses.
    static func fileName(build: String, at date: Date, scope: DiagScope, timeZone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = timeZone
        f.dateFormat = "yyyyMMdd-HHmm"
        return "penchant-debug-\(build)-\(f.string(from: date))-\(scope.rawValue).json"
    }
}
