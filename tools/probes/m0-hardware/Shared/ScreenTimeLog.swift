import Foundation

// Probe 4's shared channel, compiled into both the app and the monitor
// extension. The group is the probe's own, never Penchant's.
struct Crossing: Codable, Hashable {
    var event: String
    var at: Date
}

enum ScreenTimeLog {
    static let group = "group.com.screendead.penchant.probe"
    static let fileName = "screen-time-crossings.jsonl"
    static let defaultsKey = "crossings"
    static let errorsKey = "writeErrors"

    static var fileURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?
            .appendingPathComponent(fileName)
    }

    static var defaults: UserDefaults? { UserDefaults(suiteName: group) }

    /// Writes one crossing to both channels. A failure on one channel is noted
    /// on the other, so a dropped write can be told from a callback that never ran.
    static func record(_ event: String, at: Date = Date()) {
        let c = Crossing(event: event, at: at)
        var fileError: String?
        do { try appendToFile(c) } catch { fileError = "\(error)" }

        guard let d = defaults else { return }
        var list = (d.array(forKey: defaultsKey) as? [Data]) ?? []
        if let data = try? JSONEncoder().encode(c) { list.append(data) }
        d.set(list, forKey: defaultsKey)
        if let fileError {
            var errs = d.stringArray(forKey: errorsKey) ?? []
            errs.append("file, \(event): \(fileError)")
            d.set(errs, forKey: errorsKey)
        }
    }

    private static func appendToFile(_ c: Crossing) throws {
        guard let url = fileURL else { throw CocoaError(.fileNoSuchFile) }
        var line = try JSONEncoder().encode(c)
        line.append(0x0A)
        if !FileManager.default.fileExists(atPath: url.path) {
            // No file protection: the extension may run while the phone is locked.
            try line.write(to: url, options: [.atomic, .noFileProtection])
            return
        }
        let h = try FileHandle(forWritingTo: url)
        defer { try? h.close() }
        try h.seekToEnd()
        try h.write(contentsOf: line)
    }

    static func fileCrossings() -> [Crossing] {
        guard let url = fileURL, let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return text.split(separator: "\n").compactMap { try? JSONDecoder().decode(Crossing.self, from: Data($0.utf8)) }
    }

    static func defaultsCrossings() -> [Crossing] {
        let list = (defaults?.array(forKey: defaultsKey) as? [Data]) ?? []
        return list.compactMap { try? JSONDecoder().decode(Crossing.self, from: $0) }
    }

    static func writeErrors() -> [String] { defaults?.stringArray(forKey: errorsKey) ?? [] }

    static func clear() {
        if let url = fileURL { try? FileManager.default.removeItem(at: url) }
        defaults?.removeObject(forKey: defaultsKey)
        defaults?.removeObject(forKey: errorsKey)
    }
}
