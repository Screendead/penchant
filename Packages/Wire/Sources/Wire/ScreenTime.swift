import Foundation

/// The daily ladder the DeviceActivityMonitor extension watches, in minutes.
public enum ScreenLadder {
    public static let steps: [Int32] = [15, 30, 60, 90, 120, 180]
    /// The one activity the app schedules, midnight to midnight, repeating.
    public static let activity = "penchant.screen.day"
    public static func event(_ step: Int32) -> String { "step.\(step)" }
    public static func step(event: String) -> Int32? {
        event.hasPrefix("step.") ? Int32(event.dropFirst(5)).flatMap { steps.contains($0) ? $0 : nil } : nil
    }
}

/// One step passed, as the extension records it: which step and when. Never which apps or how many minutes.
public struct ScreenCrossing: Codable, Equatable, Sendable {
    public var step: Int32
    public var atMs: Int64
    public init(step: Int32, atMs: Int64) {
        self.step = step
        self.atMs = atMs
    }
}

/// The App Group file the extension appends to and the app drains. The extension holds no key, so the lines are
/// plain until the app seals them into the journal and removes them here.
public enum ScreenCrossingLog {
    public static let fileName = "screen-crossings.jsonl"

    public static func append(_ crossing: ScreenCrossing, in directory: URL) {
        guard var line = try? JSONEncoder().encode(crossing) else { return }
        line.append(0x0A)
        let url = directory.appendingPathComponent(fileName)
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: line)
        } else {
            try? line.write(to: url, options: .atomic)
        }
    }

    public static func read(in directory: URL) -> [ScreenCrossing] {
        guard let data = try? Data(contentsOf: directory.appendingPathComponent(fileName)) else { return [] }
        return data.split(separator: 0x0A).compactMap { try? JSONDecoder().decode(ScreenCrossing.self, from: $0) }
    }

    /// Drops the first `count` lines, once the app has sealed them.
    public static func drop(_ count: Int, in directory: URL) {
        let url = directory.appendingPathComponent(fileName)
        guard let data = try? Data(contentsOf: url) else { return }
        let rest = data.split(separator: 0x0A).dropFirst(count)
        var out = Data()
        for line in rest {
            out.append(contentsOf: line)
            out.append(0x0A)
        }
        try? out.write(to: url, options: .atomic)
    }
}
