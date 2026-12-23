import Foundation
import HealthKit
import Observation
import Wire

/// What the wrist does with a session; `WatchWorkout` on the Watch, nothing in renders.
@MainActor protocol WatchWorkoutDriving: AnyObject {
    func start(_ session: TrainToday.Session)
    func pause()
    func resume()
    func done()
    func next()
    func end()
    /// The answer to the stop screen. The Watch never ends a workout by itself.
    func carryOn()
}

/// What the Watch's Train screens read: today's sessions from the phone, and the workout under way or just ended.
@MainActor @Observable final class WatchTrainModel {
    enum Problem: Equatable, Sendable {
        /// Health access for workouts was not given on this Watch.
        case health
        case failed
    }

    private(set) var today: TrainToday?
    var face: TrainFace?
    var summary: TrainSummary?
    var problem: Problem?
    @ObservationIgnored weak var driver: (any WatchWorkoutDriving)?
    @ObservationIgnored let clock: @Sendable () -> Date
    @ObservationIgnored var calendar = Calendar.current

    init(today: TrainToday? = nil, clock: @escaping @Sendable () -> Date = Date.init) {
        self.today = today
        self.clock = clock
    }

    /// The phone has sent a list for this day, even an empty one.
    var heard: Bool { today.map { $0.day == wireDayKey(clock(), calendar) } ?? false }
    var sessions: [TrainToday.Session] { today?.current(clock(), calendar) ?? [] }

    func take(_ next: TrainToday?) { today = next }

    func start(_ session: TrainToday.Session) {
        guard face == nil else { return }
        problem = nil
        driver?.start(session)
    }
    func pause() { driver?.pause() }
    func resume() { driver?.resume() }
    func done() { driver?.done() }
    func next() { driver?.next() }
    func end() { driver?.end() }
    func carryOn() { driver?.carryOn() }
    func dismissSummary() { summary = nil }
}

/// How a session runs as a workout, as words, so the screens need no HealthKit: strength is traditional strength
/// training indoors, cardio is the person's own activity.
struct TrainActivity: Equatable, Sendable {
    let name: String
    let indoor: Bool

    init(name: String, indoor: Bool) {
        self.name = name
        self.indoor = indoor
    }

    init(kind: String, activity: String?) {
        if kind == "strength" {
            self.init(name: "strength", indoor: true)
        } else {
            let cardio = ["running", "cycling", "elliptical", "rowing", "stairs"]
            let name = activity.flatMap { cardio.contains($0) ? $0 : nil } ?? "walking"
            self.init(name: name, indoor: ["elliptical", "rowing", "stairs"].contains(name))
        }
    }
}

/// The five zones as shares of the maximum: under 60 %, then each 10 %.
enum HeartZone {
    static func of(bpm: Int32, max: Int32?) -> Int? {
        guard let max, max > 0, bpm > 0 else { return nil }
        switch Double(bpm) / Double(max) {
        case ..<0.6: return 1
        case ..<0.7: return 2
        case ..<0.8: return 3
        case ..<0.9: return 4
        default: return 5
        }
    }
}

/// The workout the Watch is running, kept so a relaunch after a crash still knows whose it is. Stored as
/// `watch.train.active`, the frozen Watch's key and shape.
struct TrainActive: Codable, Equatable, Sendable {
    var id: String?
    var title: String
    var kind: String
    var ceiling: Int32?
    var max: Int32?
    /// watch or phone.
    var by: String
    /// The workout's own id and the account it was started for (`LiveMessage`); absent from a build before them.
    var run: String?
    var uid: String?
}

/// A finished workout, for the screen that says so.
struct TrainSummary: Equatable, Sendable {
    enum Outcome: Equatable, Sendable {
        case saved
        /// Ended on the wrist inside a minute: taken for a mis-tap.
        case short
        /// The phone ended it and asked for it not to be kept.
        case discarded
        case failed
    }

    let title: String
    let outcome: Outcome
    let seconds: TimeInterval
    let avg: Int32?
    let peak: Int32?
    let kcal: Double?
}

/// What the workout screen draws, as plain values.
struct TrainFace: Equatable, Sendable {
    enum Phase: Equatable, Sendable { case starting, running, paused, saving }

    var phase: Phase = .starting
    var title = ""
    var kind = "easy"
    var started: Date?
    /// Seconds run when the clock last stopped.
    var held: TimeInterval = 0
    var bpm: Int32?
    var kcal: Double?
    var max: Int32?
    var ceiling: Int32?
    var cue: TrainCue?
    /// The reading that broke the ceiling, while its screen is up.
    var stopped: Int32?
    /// The phone has the mirrored session.
    var linked = false

    var zone: Int? { bpm.flatMap { HeartZone.of(bpm: $0, max: max) } }

    func elapsed(_ now: Date) -> TimeInterval {
        guard phase == .running, let started else { return held }
        return now.timeIntervalSince(started)
    }

    func shown(_ now: Date) -> TrainCue? { cue?.shown(at: now) }

    /// The step shown has run out with no word since: the last step sent is over its time, or the phone is asleep.
    func overdue(_ now: Date) -> Bool {
        guard phase == .running, let end = shown(now)?.endDate else { return false }
        return now.timeIntervalSince(end) > 3
    }
}

extension TrainCue {
    var endDate: Date? { ends.map { Date(timeIntervalSince1970: $0) } }
    var timed: Bool { ends != nil || left != nil }

    /// The step to show at `moment`: this cue, or, once its countdown has run out with no newer word from the phone,
    /// the step the clock has moved on to through `ahead`. Stops at a set, which waits for Done, and at the last step
    /// sent, whose end shows as over time.
    func shown(at moment: Date) -> TrainCue {
        guard paused != true, var end = ends.map({ $0 + Double(hold ?? 0) }), let ahead, !ahead.isEmpty,
            moment.timeIntervalSince1970 >= end
        else { return self }
        let t = moment.timeIntervalSince1970
        for (i, step) in ahead.enumerated() {
            let rest = Array(ahead.dropFirst(i + 1))
            var cue = TrainCue(
                n: n, title: step.title, label: step.label, total: step.secs, set: step.set, sets: step.sets,
                next: rest.first?.title, s: step.s, now: step.now, ahead: rest, more: more, taps: taps)
            guard let secs = step.secs else { return cue }
            let lead = Double(step.lead ?? 0)
            if t < end + lead { cue.label = "Get ready" }
            end += lead + Double(secs)
            cue.ends = end
            if t < end || rest.isEmpty { return cue }
        }
        return self
    }

    /// What the voice says for step `s`: as it begins, or, `soon`, a few seconds before the step after it.
    func words(for s: String, soon: Bool) -> String? {
        let steps = [TrainStep(s: self.s ?? "", title: title, now: now)] + (ahead ?? [])
        guard let i = steps.firstIndex(where: { $0.s == s }) else { return nil }
        if !soon { return steps[i].now }
        return i + 1 < steps.count ? steps[i + 1].soon : nil
    }
}

func trainClock(_ seconds: TimeInterval) -> String {
    let whole = Swift.max(0, Int(seconds.rounded(.down)))
    let (h, m, s) = (whole / 3600, (whole / 60) % 60, whole % 60)
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
}

/// A start kept as minutes after midnight, in the wearer's own format.
func trainTime(_ minutes: Int32, on day: Date, calendar: Calendar) -> String {
    let date =
        calendar.date(bySettingHour: Int(minutes / 60) % 24, minute: Int(minutes % 60), second: 0, of: day) ?? day
    return date.formatted(date: .omitted, time: .shortened)
}

/// One mapping on the Watch and the phone, so the frozen Watch's guess of a session from the activity still matches.
extension HKWorkoutConfiguration {
    convenience init(_ activity: TrainActivity) {
        self.init()
        switch activity.name {
        case "strength": activityType = .traditionalStrengthTraining
        case "running": activityType = .running
        case "cycling": activityType = .cycling
        case "elliptical": activityType = .elliptical
        case "rowing": activityType = .rowing
        case "stairs": activityType = .stairClimbing
        default: activityType = .walking
        }
        locationType = activity.indoor ? .indoor : .unknown
    }
}

enum WorkoutMark {
    /// The metadata key holding the session's id on a workout Penchant saved; the frozen apps read the same key.
    static let sessionKey = "PenchantSession"
}
