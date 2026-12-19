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
        coordinated(directory) { url in
            if let handle = try? FileHandle(forWritingTo: url) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: line)
            } else {
                try? line.write(to: url, options: .atomic)
            }
        }
    }

    public static func read(in directory: URL) -> [ScreenCrossing] {
        guard let data = try? Data(contentsOf: directory.appendingPathComponent(fileName)) else { return [] }
        return data.split(separator: 0x0A).compactMap { try? JSONDecoder().decode(ScreenCrossing.self, from: $0) }
    }

    /// Drops the first `count` lines, once the app has sealed them.
    public static func drop(_ count: Int, in directory: URL) {
        coordinated(directory) { url in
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

    /// The extension and the app are separate processes: without coordination a step appended while the app
    /// rewrites the file is lost.
    private static func coordinated(_ directory: URL, _ body: (URL) -> Void) {
        let url = directory.appendingPathComponent(fileName)
        var error: NSError?
        NSFileCoordinator().coordinate(writingItemAt: url, options: [], error: &error, byAccessor: body)
    }
}

/// One step passed on one day, in the shape the day is sealed in: `{step, at}` with `at` in milliseconds.
public struct ScreenStep: Codable, Equatable, Sendable {
    public var step: Int32
    public var at: Int64
    public init(step: Int32, at: Int64) {
        self.step = step
        self.at = at
    }
}

/// One day's passed steps, sealed as `{v:1, steps:[{step, at}]}`. Each step at most once, the first time it was
/// passed, in ladder order.
public struct ScreenDay: Codable, Equatable, Sendable {
    public var v: Int = 1
    public var steps: [ScreenStep]
    public init(steps: [ScreenStep]) { self.steps = steps }

    /// The highest step passed that day.
    public var top: Int32? { steps.map(\.step).max() }
}

/// Every day kept, keyed by its `yyyy-MM-dd` local day.
public struct ScreenDays: Codable, Equatable, Sendable {
    public var v: Int = 1
    public var days: [String: ScreenDay]
    public init(days: [String: ScreenDay] = [:]) { self.days = days }

    /// Adds crossings under the local day each happened on. A crossing already held, or recorded again later the
    /// same day (the extension can fire again when watching restarts), changes nothing, so a drain that is repeated
    /// after an interrupted one is harmless.
    public func adding(_ crossings: [ScreenCrossing], dayOf: (Int64) -> String) -> ScreenDays {
        var out = self
        for crossing in crossings where ScreenLadder.steps.contains(crossing.step) {
            let key = dayOf(crossing.atMs)
            var steps = out.days[key]?.steps ?? []
            if let i = steps.firstIndex(where: { $0.step == crossing.step }) {
                steps[i].at = min(steps[i].at, crossing.atMs)
            } else {
                steps.append(ScreenStep(step: crossing.step, at: crossing.atMs))
            }
            steps.sort { $0.step < $1.step }
            out.days[key] = ScreenDay(steps: steps)
        }
        return out
    }
}
