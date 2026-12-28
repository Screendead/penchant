import Foundation

/// A workout as Health recorded it, read on the device.
public struct HealthWorkout: Equatable, Sendable {
    public var start: Date
    public var end: Date
    /// "running", "yoga".
    public var activity: String
    public var km: Double?
    /// Saved by Penchant for a session of the plan: never training outside it, however late that session is logged.
    public var own: Bool
    /// The session it was run for, as the Watch app marked it: "2026-12-20_w03-str-a".
    public var session: String?

    public init(start: Date, end: Date, activity: String, km: Double? = nil, own: Bool = false, session: String? = nil) {
        self.start = start
        self.end = end
        self.activity = activity
        self.km = km
        self.own = own
        self.session = session
    }
}

extension CoachState {
    /// With every workout in `found` it does not hold yet, by the second it began, numbered `w<n>`; the oldest go past
    /// `maxWorkouts` (`lib/train/coach/outside.dart` `recordWorkouts` on `master`, whose records these join).
    public func recording(_ found: [HealthWorkout]) -> CoachState {
        var s = self
        var known = Set(workouts.map { $0.startMs / 1000 })
        for h in found.sorted(by: { $0.start < $1.start }) where !h.own && h.end > h.start {
            let start = Int64(h.start.timeIntervalSince1970 * 1000)
            guard known.insert(start / 1000).inserted else { continue }
            s.workouts.append(
                WorkoutRecord(
                    id: "w\(s.nextWorkout)", startMs: start, minutes: min(max(Int64(h.end.timeIntervalSince(h.start) / 60), 1), 1440),
                    activity: String(h.activity.prefix(30)), km: h.km.flatMap { (0...1000).contains($0) ? $0 : nil }))
            s.nextWorkout += 1
        }
        s.workouts = Array(s.workouts.sorted { $0.startMs < $1.startMs }.suffix(Self.maxWorkouts))
        return s
    }
}
