import Foundation

// What Train says to the watch and the watch says back: today's sessions
// (beside the habits in the application context), and the small messages a
// running workout exchanges through its mirrored session. Compiled into
// Runner, the watch app and its complications. Foundation only:
// tools/watch-model.test.sh runs it on the Mac. The Dart side of every shape
// here is lib/train/live/live_wire.dart; test/train_live_fixture.json holds
// one of each, read by both sides' tests.

// Today's sessions as the iPhone last published them. It rides in the same
// application context as WatchContext under its own key, so a watch app from
// before Train never sees it and WatchContext's version stays as it is.
struct TrainToday: Codable, Equatable {
  static let key = "train"
  // A context is replaced whole and kept by the system: this stays small.
  static let maxBytes = 4096
  static let maxSessions = 6

  // The iPhone's local day the list is for.
  let day: String
  // The maximum heart rate the zones colour by, when the profile gives one.
  let max: Int?
  let sessions: [Session]

  struct Session: Codable, Equatable, Identifiable {
    let id: String
    let title: String
    // SessionKind's name: walk, easy, intervals, strength.
    let kind: String
    // CardioActivity's name, for a session that is not strength.
    let activity: String?
    let minutes: Int
    // The planned start as minutes after local midnight.
    let at: Int?
    // The heart rate at which the session stops, in bpm.
    let stop: Int?
  }

  init(day: String, max: Int?, sessions: [Session]) {
    self.day = day
    self.max = max
    self.sessions = sessions
  }

  init?(data: Data) {
    guard data.count <= Self.maxBytes, let today = try? JSONDecoder().decode(TrainToday.self, from: data),
      today.sessions.count <= Self.maxSessions
    else { return nil }
    self = today
  }

  init?(dictionary: [String: Any]) {
    guard let data = dictionary[Self.key] as? Data else { return nil }
    self.init(data: data)
  }

  // What the list shows at now: nothing of another day's.
  func current(_ now: Date, _ calendar: Calendar = .current) -> [Session] {
    isFor(now, calendar) ? sessions : []
  }

  func isFor(_ now: Date, _ calendar: Calendar = .current) -> Bool {
    day == WatchDay.key(now, calendar)
  }
}

// How a session runs on the watch: the names HealthKit's activity types are
// chosen by, kept as words so this file needs no HealthKit.
struct TrainActivity: Equatable {
  let name: String
  let indoor: Bool

  init(name: String, indoor: Bool) {
    self.name = name
    self.indoor = indoor
  }

  // As WorkoutChannel.swift chooses for WorkoutKit: strength is traditional
  // strength training indoors, cardio is the person's own activity.
  init(kind: String, activity: String?) {
    if kind == "strength" {
      self.init(name: "strength", indoor: true)
    } else {
      let name = ["running", "cycling", "elliptical", "rowing", "stairs"].contains(activity) ? activity! : "walking"
      self.init(name: name, indoor: ["elliptical", "rowing", "stairs"].contains(name))
    }
  }
}

// A step after the one a cue is for, as far as the clock alone will go: the
// watch moves through these itself while the iPhone is asleep in a pocket.
struct TrainStep: Codable, Equatable {
  // The step's identity in the session ("12.0", a move "12.2"): a change of
  // it is a change of step, which the wrist feels.
  var s: String
  var title: String
  var label: String?
  // A timed step's length; none on a set, which waits for Done and so ends
  // what the watch can foresee.
  var secs: Int?
  // The 3-2-1 before a timed step, counted in the step that begins.
  var lead: Int?
  var set: Int?
  var sets: Int?
  // What the voice says a few seconds before the step ("Brisk walk next,
  // 10 minutes") and as it begins ("Brisk walk").
  var soon: String?
  var now: String?
}

// What the watch shows for the step the iPhone's player is on.
struct TrainCue: Codable, Equatable {
  // Rises with each cue of a session: a late one never replaces a newer one.
  // Milliseconds since the epoch, so 64 bits: Int is 32 on arm64_32 watches,
  // where a cue with a plain Int failed to decode and was dropped.
  var n: Int64
  var title: String
  var label: String?
  // A running countdown's end and a held one's seconds left; neither on a
  // step that waits for Done.
  var ends: Double?
  var left: Int?
  // The step's whole length, for the ring.
  var total: Int?
  var set: Int?
  var sets: Int?
  // The step's heart-rate range in bpm, either end alone allowed.
  var lo: Int?
  var hi: Int?
  var next: String?
  var paused: Bool?
  // This step's identity and spoken words, as TrainStep's.
  var s: String?
  var now: String?
  // The steps the clock will move through after this one, and whether more
  // follow than were sent.
  var ahead: [TrainStep]?
  var more: Bool?
  // The wearer turned the watch's taps at each step off in Train's settings.
  var taps: Bool?

  var endDate: Date? { ends.map { Date(timeIntervalSince1970: $0) } }
  var timed: Bool { ends != nil || left != nil }

  // The step to show at a moment: this cue, or, once its countdown has run
  // out with no newer word from the iPhone, the step the clock has moved on
  // to through `ahead`. Stops at a set, which waits for Done, and at the last
  // step sent, whose end the face shows as over time.
  func shown(at moment: Date) -> TrainCue {
    guard paused != true, var end = ends, let ahead, !ahead.isEmpty, moment.timeIntervalSince1970 >= end else {
      return self
    }
    let t = moment.timeIntervalSince1970
    for (i, step) in ahead.enumerated() {
      let rest = Array(ahead.dropFirst(i + 1))
      var cue = TrainCue(
        n: n, title: step.title, label: step.label, ends: nil, left: nil, total: step.secs, set: step.set,
        sets: step.sets, lo: nil, hi: nil, next: rest.first?.title, paused: nil, s: step.s, now: step.now,
        ahead: rest, more: more, taps: taps)
      guard let secs = step.secs else { return cue }
      let lead = Double(step.lead ?? 0)
      if t < end + lead { cue.label = "Get ready" }
      end += lead + Double(secs)
      cue.ends = end
      if t < end || rest.isEmpty { return cue }
    }
    return self
  }

  // What the voice says for step `s`: as it begins, or, `soon`, a few
  // seconds before the step after it.
  func words(for s: String, soon: Bool) -> String? {
    let steps = [TrainStep(s: self.s ?? "", title: title, now: now)] + (ahead ?? [])
    guard let i = steps.firstIndex(where: { $0.s == s }) else { return nil }
    if !soon { return steps[i].now }
    return i + 1 < steps.count ? steps[i + 1].soon : nil
  }
}

// One message through the mirrored workout session, either way, as JSON with
// short keys. A kind this build does not know is dropped, and a key it does
// not know is ignored, so the two apps may be a version apart.
struct LiveMessage: Codable, Equatable {
  // The key an ended message also travels under in a WatchConnectivity user
  // info, which is delivered whenever the two next meet: the mirror may be
  // down when a workout ends on the wrist.
  static let endedKey = "trainEnded"

  // The key a cue also travels under in a WatchConnectivity message, the
  // second road for when the mirror is down.
  static let cueKey = "trainCue"
  // And a mark, watch to iPhone, and the watch's state while the mirror is
  // down, so the iPhone still knows the workout runs and sends its cues.
  static let markKey = "trainMark"
  static let stateKey = "trainState"
  // And the watch's word that a start asked from the iPhone could not begin,
  // as a message while the iPhone is reachable, else a user info.
  static let failedKey = "trainFailed"

  enum Kind: String {
    // iPhone to watch.
    case hello, begin, cue, end, clear
    // Watch to iPhone. A mark is the watch's word that step `s` is about to
    // end (`w` "soon") or has begun ("now"), so the iPhone can sound it.
    // Failed says a start the iPhone asked for did not begin, and `why`.
    case vitals = "v", state = "s", command = "c", stop, ended = "e", mark = "m", failed = "f"
  }

  enum Command: String {
    case pause, resume, done, next, end
  }

  var t: String
  // The session's id (ScheduledSession.id), once the watch knows it.
  var id: String?
  // When it happened, in seconds since the epoch.
  var at: Double?
  var bpm: Int?
  // Active energy since the start.
  var kcal: Double?
  // starting, running, paused or ended.
  var st: String?
  // The workout's start.
  var t0: Double?
  // Who started it: watch or phone.
  var by: String?
  var c: String?
  var title: String?
  var kind: String?
  // The ceiling in bpm and the maximum the zones colour by.
  var ceiling: Int?
  var max: Int?
  var cue: TrainCue?
  var save: Bool?
  // The finished workout: its length, mean and peak heart rate.
  var secs: Double?
  var avg: Int?
  var peak: Int?
  // A mark's step and which word: soon or now.
  var s: String?
  var w: String?
  // Why a start failed: health (not allowed to record workouts) or failed.
  var why: String?

  init(_ kind: Kind) {
    t = kind.rawValue
  }

  var kindRead: Kind? { Kind(rawValue: t) }
  var command: Command? { c.flatMap(Command.init) }

  var data: Data { (try? JSONEncoder().encode(self)) ?? Data() }

  init?(data: Data) {
    guard let message = try? JSONDecoder().decode(LiveMessage.self, from: data), message.kindRead != nil else {
      return nil
    }
    self = message
  }
}

// The stop ceiling, judged on the watch so it holds with the iPhone asleep:
// the heart rate at or over the ceiling for a whole window of readings, never
// one reading. It fires once, then again only after the rate has settled.
struct StopCeiling: Equatable {
  static let window: TimeInterval = 20
  static let minReadings = 3
  // Readings further apart than this are not one stretch.
  static let maxGap: TimeInterval = 20
  // How far under the ceiling the rate must fall before it can fire again.
  static let settle = 10

  var ceiling: Int? {
    didSet { if ceiling != oldValue { reset() } }
  }
  private(set) var armed = true
  private var from: Date?
  private var last: Date?
  private var count = 0
  private var sum = 0

  init(ceiling: Int? = nil) {
    self.ceiling = ceiling
  }

  private mutating func reset() {
    from = nil
    last = nil
    count = 0
    sum = 0
  }

  // The stretch's mean when this reading makes the stop fire, else nil.
  mutating func add(bpm: Int, at: Date) -> Int? {
    guard let ceiling, ceiling > 0 else { return nil }
    if let last, at <= last { return nil }
    guard bpm >= ceiling else {
      reset()
      if bpm <= ceiling - Self.settle { armed = true }
      return nil
    }
    if let last, at.timeIntervalSince(last) > Self.maxGap { reset() }
    if from == nil { from = at }
    last = at
    count += 1
    sum += bpm
    guard armed, count >= Self.minReadings, let from, at.timeIntervalSince(from) >= Self.window else { return nil }
    armed = false
    return Int((Double(sum) / Double(count)).rounded())
  }
}

// The five zones as shares of the maximum: under 60 %, then each 10 %.
enum HeartZone {
  static func of(bpm: Int, max: Int?) -> Int? {
    guard let max, max > 0, bpm > 0 else { return nil }
    let share = Double(bpm) / Double(max)
    switch share {
    case ..<0.6: return 1
    case ..<0.7: return 2
    case ..<0.8: return 3
    case ..<0.9: return 4
    default: return 5
    }
  }
}

// The workout the watch is running, kept in its store so a relaunch after a
// crash still knows whose it is.
struct TrainActive: Codable, Equatable {
  var id: String?
  var title: String
  var kind: String
  var ceiling: Int?
  var max: Int?
  // watch or phone.
  var by: String
}

// A finished workout, for the screen that says so.
struct TrainSummary: Equatable {
  enum Outcome: Equatable {
    case saved
    // Ended on the wrist inside a minute: taken for a mis-tap.
    case short
    // The iPhone ended it and asked for it not to be kept.
    case discarded
    case failed
  }

  let title: String
  let outcome: Outcome
  let seconds: TimeInterval
  var saved: Bool { outcome == .saved }
  let avg: Int?
  let peak: Int?
  let kcal: Double?
}

// What the workout screen draws, as plain values: tools/watch-render.sh
// draws it on the Mac with no session behind it.
struct TrainFace: Equatable {
  enum Phase: Equatable {
    case starting, running, paused, saving
  }

  var phase: Phase = .starting
  var title = ""
  var kind = "easy"
  var started: Date?
  // Seconds run when the clock was last stopped.
  var held: TimeInterval = 0
  var bpm: Int?
  var kcal: Double?
  var max: Int?
  var ceiling: Int?
  var cue: TrainCue?
  // The reading that broke the ceiling, while its screen is up.
  var stopped: Int?
  // The iPhone has the mirrored session.
  var linked = false

  var zone: Int? { bpm.flatMap { HeartZone.of(bpm: $0, max: max) } }

  // The step to show at now, the watch moving on by itself while the iPhone
  // is quiet (TrainCue.shown).
  func shown(_ now: Date) -> TrainCue? { cue?.shown(at: now) }

  // The step shown has run out with no word since: the last step sent is
  // over its time, or the iPhone is asleep.
  func overdue(_ now: Date) -> Bool {
    guard phase == .running, let end = shown(now)?.endDate else { return false }
    return now.timeIntervalSince(end) > 3
  }
}

func trainClock(_ seconds: TimeInterval) -> String {
  let whole = Swift.max(0, Int(seconds.rounded(.down)))
  let (h, m, s) = (whole / 3600, (whole / 60) % 60, whole % 60)
  return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
}

// A start time kept as minutes after midnight, in the wearer's own format.
func trainTime(_ minutes: Int, on day: Date = Date(), calendar: Calendar = .current) -> String {
  let date = calendar.date(bySettingHour: (minutes / 60) % 24, minute: minutes % 60, second: 0, of: day) ?? day
  let formatter = DateFormatter()
  formatter.calendar = calendar
  formatter.timeZone = calendar.timeZone
  formatter.dateStyle = .none
  formatter.timeStyle = .short
  return formatter.string(from: date)
}
