import Foundation

/// One thing the iPhone hears from the Watch about a live workout, or that its own link says about it: a state
/// (`s`), a reading (`v`), a command (`c`, `stop`), the end (`e`) or a failed start (`fail`). Read field by field:
/// a malformed field is dropped, a malformed required one drops the event, and an unknown kind or key is ignored,
/// since the Watch app may be a version ahead or behind. Times on the wire are seconds since the epoch.
public struct LiveEvent: Equatable, Sendable {
    public enum State: String, Sendable { case idle, starting, running, paused, ended }
    public enum CommandKind: String, Sendable { case pause, resume, done, next, end, stopCeiling }
    public enum Problem: String, Sendable, CaseIterable {
        case noAnswer, notLaunched, phoneHealth, watchHealth, watchFailed
    }

    public struct Sample: Equatable, Sendable {
        public var atMs: Int64
        public var bpm: Int32
        public var kcal: Double?
    }

    public struct Command: Equatable, Sendable {
        public var kind: CommandKind
        public var bpm: Int32?
        public var atMs: Int64?
    }

    public struct Summary: Equatable, Sendable {
        public var sessionId: String?
        public var saved: Bool
        public var lengthSeconds: Int64
        public var avgBpm: Int32?
        public var peakBpm: Int32?
        public var kcal: Double?
    }

    public var state: State?
    public var sessionId: String?
    public var startedAtMs: Int64?
    public var startedOnWatch: Bool?
    public var linked: Bool?
    public var sample: Sample?
    public var command: Command?
    public var summary: Summary?
    public var failed = false
    public var problem: Problem?

    /// The longest session id taken, in UTF-16 units.
    public static let maxIdUnits = 128
    /// A plausible heart rate, as the coach's contract bounds one.
    public static let bpmRange: ClosedRange<Int32> = 30...240

    public static func read(_ data: Data) -> LiveEvent? {
        WireJSON.parse(data).flatMap(read)
    }

    public static func read(_ raw: WireJSON) -> LiveEvent? {
        guard case .object = raw else { return nil }
        var event = LiveEvent()
        if let id = raw["id"]?.string, !id.isEmpty, id.utf16.count <= maxIdUnits { event.sessionId = id }
        event.state = raw["st"]?.string.flatMap(State.init)
        event.startedAtMs = time(raw["t0"])
        event.startedOnWatch = switch raw["by"]?.string {
        case "watch": true
        case "phone": false
        default: nil
        }
        event.linked = raw["linked"]?.bool
        let at = time(raw["at"])
        switch raw["t"]?.string {
        case "s":
            return event
        case "v":
            guard let bpm = bpm(raw["bpm"]), let at else { return nil }
            event.sample = Sample(atMs: at, bpm: bpm, kcal: energy(raw["kcal"]))
            return event
        case "c":
            guard let name = raw["c"]?.string, name != "stopCeiling", let kind = CommandKind(rawValue: name) else {
                return nil
            }
            event.command = Command(kind: kind, bpm: nil, atMs: at)
            return event
        case "stop":
            guard let bpm = bpm(raw["bpm"]) else { return nil }
            event.command = Command(kind: .stopCeiling, bpm: bpm, atMs: at)
            return event
        case "e":
            event.state = .ended
            let secs = raw["secs"]?.number.flatMap { $0.isFinite && $0 > 0 ? roundedInt64($0) : nil } ?? 0
            event.summary = Summary(
                sessionId: event.sessionId, saved: raw["save"]?.bool == true, lengthSeconds: secs,
                avgBpm: bpm(raw["avg"]), peakBpm: bpm(raw["peak"]), kcal: energy(raw["kcal"]))
            return event
        case "fail":
            var failed = LiveEvent()
            failed.failed = true
            failed.problem = raw["why"]?.string.flatMap(Problem.init)
            return failed
        default:
            return nil
        }
    }

    private static func time(_ value: WireJSON?) -> Int64? {
        guard let seconds = value?.number, seconds > 0 else { return nil }
        return roundedInt64(seconds * 1000)
    }

    private static func bpm(_ value: WireJSON?) -> Int32? {
        guard let n = value?.number, n.isFinite, n.magnitude < 1e6, let bpm = roundedInt32(n),
            bpmRange.contains(bpm)
        else { return nil }
        return bpm
    }

    private static func energy(_ value: WireJSON?) -> Double? {
        guard let kcal = value?.number, kcal.isFinite, kcal >= 0 else { return nil }
        return kcal
    }
}
