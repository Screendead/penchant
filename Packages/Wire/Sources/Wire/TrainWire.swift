import Foundation

// What Train tells the Watch and the Watch tells back: today's sessions (beside the habits in the application
// context) and the small messages a running workout exchanges through its mirrored session. Fixed-width integers
// only: `Int` is 32 bits on an arm64_32 Watch, where a cue's `n` (epoch milliseconds) once failed to decode.

/// A local day as `yyyy-MM-dd` in `calendar`'s zone.
public func wireDayKey(_ date: Date, _ calendar: Calendar) -> String {
    let c = calendar.dateComponents([.year, .month, .day], from: date)
    return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
}

/// Today's sessions as the iPhone last published them: App Group key `watch.train`, application-context key `train`.
public struct TrainToday: Codable, Equatable, Sendable {
    public static let key = "train"
    public static let groupKey = "watch.train"
    /// A context is replaced whole and kept by the system: this stays small.
    public static let maxBytes = 4096
    public static let maxSessions = 6

    /// The iPhone's local day the list is for.
    public var day: String
    /// The maximum heart rate the zones colour by, when the profile gives one.
    public var max: Int32?
    public var sessions: [Session]

    public struct Session: Codable, Equatable, Sendable, Identifiable {
        public var id: String
        public var title: String
        /// walk, easy, intervals or strength.
        public var kind: String
        /// The person's cardio activity, for a session that is not strength.
        public var activity: String?
        public var minutes: Int32
        /// The planned start as minutes after local midnight.
        public var at: Int32?
        /// The heart rate at which the session stops, in bpm.
        public var stop: Int32?

        public init(
            id: String, title: String, kind: String, activity: String?, minutes: Int32, at: Int32?, stop: Int32?
        ) {
            self.id = id
            self.title = title
            self.kind = kind
            self.activity = activity
            self.minutes = minutes
            self.at = at
            self.stop = stop
        }
    }

    public init(day: String, max: Int32?, sessions: [Session]) {
        self.day = day
        self.max = max
        self.sessions = sessions
    }

    /// As the Watch reads it: nil past 4096 bytes or 6 sessions, or on any field it cannot read.
    public init?(data: Data) {
        guard data.count <= Self.maxBytes, let today = try? JSONDecoder().decode(TrainToday.self, from: data),
            today.sessions.count <= Self.maxSessions
        else { return nil }
        self = today
    }

    public init?(dictionary: [String: Any]) {
        guard let data = dictionary[Self.key] as? Data else { return nil }
        self.init(data: data)
    }

    public var data: Data { (try? JSONEncoder().encode(self)) ?? Data() }

    /// A session the plan has scheduled, as the list needs it.
    public struct Planned: Equatable, Sendable {
        public var id: String
        public var title: String
        /// walk, easy, intervals, strength or snack.
        public var kind: String
        public var minutes: Int32
        public var at: Date
        /// The session's stop ceiling in bpm, if any.
        public var stop: Int32?

        public init(id: String, title: String, kind: String, minutes: Int32, at: Date, stop: Int32?) {
            self.id = id
            self.title = title
            self.kind = kind
            self.minutes = minutes
            self.at = at
            self.stop = stop
        }
    }

    /// The list for `now`'s day: the first six of that day's sessions in the order given, snacks left out, each
    /// title cut to fit (`WireText.title`).
    public static func build(_ sessions: [Planned], now: Date, cardio: String, hrMax: Int32?, calendar: Calendar)
        -> TrainToday
    {
        let day = calendar.startOfDay(for: now)
        let kept = sessions.filter { $0.kind != "snack" && calendar.startOfDay(for: $0.at) == day }
            .prefix(maxSessions)
        return TrainToday(
            day: wireDayKey(day, calendar), max: hrMax,
            sessions: kept.map { s in
                let hm = calendar.dateComponents([.hour, .minute], from: s.at)
                return Session(
                    id: s.id, title: WireText.title(s.title), kind: s.kind,
                    activity: s.kind == "strength" ? nil : cardio, minutes: s.minutes,
                    at: Int32((hm.hour ?? 0) * 60 + (hm.minute ?? 0)), stop: s.stop)
            })
    }

    /// What the list shows at `now`: nothing of another day's.
    public func current(_ now: Date, _ calendar: Calendar) -> [Session] {
        day == wireDayKey(now, calendar) ? sessions : []
    }
}

/// A step after the one a cue is for, as far as the clock alone will go: the Watch moves through these itself
/// while the iPhone is asleep in a pocket.
public struct TrainStep: Codable, Equatable, Sendable {
    /// The step's identity in the session ("12.0", a move "12.2").
    public var s: String
    public var title: String
    public var label: String?
    /// A timed step's length; none on a set, which waits for Done.
    public var secs: Int32?
    /// The 3-2-1 before a timed step; absent when 0.
    public var lead: Int32?
    public var set: Int32?
    public var sets: Int32?
    /// What the voice says a few seconds before the step and as it begins.
    public var soon: String?
    public var now: String?

    public init(
        s: String, title: String, label: String? = nil, secs: Int32? = nil, lead: Int32 = 0, set: Int32? = nil,
        sets: Int32? = nil, soon: String? = nil, now: String? = nil
    ) {
        self.s = s
        self.title = title
        self.label = label
        self.secs = secs
        self.lead = lead > 0 ? lead : nil
        self.set = set
        self.sets = sets
        self.soon = soon
        self.now = now
    }
}

/// What the Watch shows for the step the iPhone's player is on.
public struct TrainCue: Codable, Equatable, Sendable {
    /// Rises with each cue of a session: a late one never replaces a newer one. Epoch milliseconds.
    public var n: Int64
    public var title: String
    public var label: String?
    /// A running countdown's end in seconds since the epoch, and a held one's seconds left; neither on a step that
    /// waits for Done.
    public var ends: Double?
    public var left: Int32?
    public var total: Int32?
    public var set: Int32?
    public var sets: Int32?
    /// The step's heart-rate range in bpm, either end alone allowed.
    public var lo: Int32?
    public var hi: Int32?
    public var next: String?
    public var paused: Bool?
    public var s: String?
    public var now: String?
    public var ahead: [TrainStep]?
    public var more: Bool?
    /// False when the wearer turned the Watch's taps at each step off; absent otherwise.
    public var taps: Bool?
    /// The iPhone keeps this recovery going up to this many seconds past its end while the heart is over `hi`; the
    /// Watch waits as long before it moves on by itself.
    public var hold: Int32?

    public init(
        n: Int64, title: String, label: String? = nil, ends: Double? = nil, left: Int32? = nil, total: Int32? = nil,
        set: Int32? = nil, sets: Int32? = nil, lo: Int32? = nil, hi: Int32? = nil, next: String? = nil,
        paused: Bool? = nil, s: String? = nil, now: String? = nil, ahead: [TrainStep]? = nil, more: Bool? = nil,
        taps: Bool? = nil, hold: Int32? = nil
    ) {
        self.n = n
        self.title = title
        self.label = label
        self.ends = ends
        self.left = left
        self.total = total
        self.set = set
        self.sets = sets
        self.lo = lo
        self.hi = hi
        self.next = next
        self.paused = paused
        self.s = s
        self.now = now
        self.ahead = ahead
        self.more = more
        self.taps = taps
        self.hold = hold
    }

    /// The player's step as the Watch is told it. A held countdown sends its seconds left and no end; flags are
    /// sent only when they differ from the Watch's default.
    public static func make(
        n: Int64, title: String, label: String? = nil, endsAtMs: Int64? = nil, secondsLeft: Int32? = nil,
        totalSeconds: Int32? = nil, set: Int32? = nil, sets: Int32? = nil, bpmLow: Int32? = nil,
        bpmHigh: Int32? = nil, next: String? = nil, paused: Bool = false, step: String? = nil,
        sayNow: String? = nil, ahead: [TrainStep] = [], more: Bool = false, taps: Bool = true, hold: Int32? = nil
    ) -> TrainCue {
        TrainCue(
            n: n, title: WireText.title(title), label: label,
            ends: secondsLeft == nil ? endsAtMs.map { Double($0) / 1000 } : nil, left: secondsLeft,
            total: totalSeconds, set: set, sets: sets, lo: bpmLow, hi: bpmHigh, next: next,
            paused: paused ? true : nil, s: step, now: sayNow, ahead: ahead.isEmpty ? nil : ahead,
            more: more ? true : nil, taps: taps ? nil : false, hold: hold)
    }
}

/// One message through the mirrored workout session, either way, as JSON with short keys. A kind this build does
/// not know is dropped, and a key it does not know is ignored, so the two apps may be a version apart.
public struct LiveMessage: Codable, Equatable, Sendable {
    /// The keys a message also travels under in WatchConnectivity when the mirror is down.
    public static let endedKey = "trainEnded"
    public static let cueKey = "trainCue"
    public static let markKey = "trainMark"
    public static let stateKey = "trainState"
    public static let failedKey = "trainFailed"
    /// A tap or a stop on the wrist, sent by both roads and acted on once.
    public static let commandKey = "trainCommand"
    /// The iPhone's other words, for when the mirror is down.
    public static let wordKey = "trainWord"
    /// The account that was erased on the iPhone: its uid. The Watch drops what it still holds for it.
    public static let erasedKey = "trainErased"

    public enum Kind: String, Sendable {
        // iPhone to Watch. `logged`: the end heard for `run` is dealt with, so the Watch need not say it again.
        case hello, begin, cue, end, clear, logged
        // Watch to iPhone.
        case vitals = "v", state = "s", command = "c", stop, ended = "e", mark = "m", failed = "f"
    }

    public enum Command: String, Sendable {
        case pause, resume, done, next, end
    }

    public var t: String
    /// The session as the plan names it, which a workout in Health carries.
    public var id: String?
    /// This one workout, and the id of the log it leaves: made where the session starts, and the iPhone's `begin` gives
    /// a workout it asked for its own. Absent from a Watch app older than 2026-12-23.
    public var run: String?
    /// The account the Watch showed when the workout started.
    public var uid: String?
    /// When it happened, in seconds since the epoch.
    public var at: Double?
    public var bpm: Int32?
    public var kcal: Double?
    /// starting, running, paused or ended.
    public var st: String?
    /// The workout's start, in seconds since the epoch.
    public var t0: Double?
    /// watch or phone.
    public var by: String?
    public var c: String?
    public var title: String?
    public var kind: String?
    /// The person's cardio activity, which decides how Health files the workout.
    public var activity: String?
    public var ceiling: Int32?
    public var max: Int32?
    public var cue: TrainCue?
    public var save: Bool?
    public var secs: Double?
    public var avg: Int32?
    public var peak: Int32?
    /// A mark's step and which word: soon or now. On a command, the step the wrist showed at the tap.
    public var s: String?
    public var w: String?
    /// Why a start failed: health or failed. On an end, `discarded` when the iPhone asked for nothing to be kept: a
    /// false `save` alone may be a workout Health did not confirm.
    public var why: String?

    public init(_ kind: Kind) {
        t = kind.rawValue
    }

    public var kindRead: Kind? { Kind(rawValue: t) }
    public var command: Command? { c.flatMap(Command.init) }

    public var data: Data { (try? JSONEncoder().encode(self)) ?? Data() }

    public init?(data: Data) {
        guard let message = try? JSONDecoder().decode(LiveMessage.self, from: data), message.kindRead != nil else {
            return nil
        }
        self = message
    }

    public static let discarded = "discarded"

    /// A start from the iPhone: the session, its stop ceiling in bpm and the maximum the zones colour by.
    public static func begin(
        id: String, run: String? = nil, title: String, kind: String, activity: String? = nil, ceiling: Int32?, max: Int32?
    ) -> LiveMessage {
        var m = LiveMessage(.begin)
        m.id = id
        m.run = run
        m.title = WireText.title(title)
        m.kind = kind
        m.activity = activity
        m.ceiling = ceiling
        m.max = max
        return m
    }

    public static func cue(_ cue: TrainCue) -> LiveMessage {
        var m = LiveMessage(.cue)
        m.cue = cue
        return m
    }
}
