import Flutter
import Foundation
import HealthKit
import WatchConnectivity

// The iPhone's side of a Train workout running on the Apple Watch
// (ios/PenchantWatch/TrainWorkout.swift). The watch owns the workout and
// mirrors its session here; this holds the mirrored session, passes the
// watch's messages to Dart (lib/train/live/live_workout.dart) and Dart's to
// the watch. Messages are LiveMessage JSON (ios/PenchantWatch/TrainModel.swift)
// and cross to Dart as the same maps, so one fixture pins both sides.
// Runner targets iOS 15; mirroring is iOS 17's, so all of it sits behind
// availability.
enum LiveWorkoutChannel {
  static let methodsName = "com.screendead.penchant/live_workout"
  static let eventsName = "com.screendead.penchant/live_workout/events"

  // From didFinishLaunching: the watch may start a workout, and the system
  // launch this app for it, with no Flutter engine running yet.
  static func start() {
    if #available(iOS 17.0, *) {
      LiveMirror.shared.listen()
    }
  }

  // The watch's word that a workout ended, by WatchConnectivity
  // (WatchLink): it arrives even when the mirror was down at the end.
  static func ended(_ data: Data) {
    if #available(iOS 17.0, *) {
      DispatchQueue.main.async { LiveMirror.shared.ended(data) }
    }
  }

  // A step mark, or the workout's state, from the watch by WatchConnectivity
  // (WatchLink), which wakes this app in the background even with the
  // mirror down.
  static func marked(_ data: Data) {
    if #available(iOS 17.0, *) {
      DispatchQueue.main.async { LiveMirror.shared.marked(data) }
    }
  }

  // The watch's word that a start asked from here could not begin there
  // (WatchLink): Health refused on the watch, or the session would not start.
  // A watch app from before this never sends it; the start's deadline covers
  // that.
  static func failed(_ data: Data) {
    if #available(iOS 17.0, *) {
      DispatchQueue.main.async { LiveMirror.shared.failed(data) }
    }
  }

  static func register(with registrar: FlutterPluginRegistrar) {
    FlutterEventChannel(name: eventsName, binaryMessenger: registrar.messenger())
      .setStreamHandler(LiveEvents.shared)
    let channel = FlutterMethodChannel(name: methodsName, binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { call, result in
      let args = call.arguments as? [String: Any] ?? [:]
      if call.method == "publishToday" {
        publish(args["json"] as? String)
        return result(nil)
      }
      guard #available(iOS 17.0, *), HKHealthStore.isHealthDataAvailable() else {
        switch call.method {
        case "availability": result("unsupported")
        case "status": result(["t": "s", "st": "idle"])
        case "requestAccess", "start": result(false)
        case "accessAnswer": result("unasked")
        default: result(nil)
        }
        return
      }
      LiveMirror.shared.handle(call.method, args, result)
    }
  }

  // Today's sessions for the watch app, kept in the App Group so a launch
  // in the background still sends them beside the habits (WatchLink.send).
  private static func publish(_ json: String?) {
    let defaults = UserDefaults(suiteName: appGroup)
    if let data = json?.data(using: .utf8), let today = TrainToday(data: data), !today.sessions.isEmpty {
      defaults?.set(data, forKey: WatchLink.trainKey)
    } else {
      defaults?.removeObject(forKey: WatchLink.trainKey)
    }
    WatchLink.shared.send()
  }
}

// What Dart has not heard yet. The watch's messages arrive whether or not a
// Flutter engine is listening; they are held here and replayed, oldest
// first, when Dart attaches. Main thread only.
final class LiveEvents: NSObject, FlutterStreamHandler {
  static let shared = LiveEvents()
  // An hour of readings at one every 5 seconds; older ones are dropped,
  // never a start, an end or a stop.
  static let maxReadings = 720

  private var sink: FlutterEventSink?
  private var held: [[String: Any]] = []

  func emit(_ event: [String: Any]) {
    if let sink {
      sink(event)
      return
    }
    let kind = event["t"] as? String
    // Only the latest state matters to a late listener.
    if kind == "s" { held.removeAll { $0["t"] as? String == "s" } }
    held.append(event)
    if kind == "v", held.filter({ $0["t"] as? String == "v" }).count > Self.maxReadings,
      let oldest = held.firstIndex(where: { $0["t"] as? String == "v" })
    {
      held.remove(at: oldest)
    }
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    sink = events
    let replay = held
    held = []
    for event in replay { events(event) }
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    sink = nil
    return nil
  }
}

@available(iOS 17.0, *)
final class LiveMirror: NSObject, HKWorkoutSessionDelegate {
  static let shared = LiveMirror()
  // How long a start waits for the watch app to open (startWatchApp), whose
  // completion is reported never to come with the watch off or out of reach.
  // Dart waits a little longer (liveStartTimeout in live_channel.dart).
  private static let answerWait: TimeInterval = 25
  // How long a start the watch app opened for waits for its session to be
  // mirrored back.
  private static let startWait: TimeInterval = 30

  private let store = HKHealthStore()
  // All below on the main thread; HealthKit calls on queues of its own.
  private var session: HKWorkoutSession?
  private var state = "idle"
  private var id: String?
  private var t0: Double?
  private var by: String?
  private var told: [String: AnyHashable] = [:]
  // What Dart last asked the watch to show, sent again to each new mirrored
  // session: the link drops and returns with a new session object.
  private var begin: Data?
  private var cue: Data?
  private var ending: Data?
  private var starting: DispatchWorkItem?
  // The start Dart is waiting on, answered exactly once (answer).
  private var pending: FlutterResult?
  // When the workout last heard to have ended did, by the watch's clock:
  // its end arrives twice, over the mirror and by WatchConnectivity.
  private var endedAt: Double?
  // The session a start that gave up waiting for the mirror asked for: the
  // watch may still be running it, and say so by WatchConnectivity.
  private var askedFor: String?

  func listen() {
    store.workoutSessionMirroringStartHandler = { [weak self] session in
      DispatchQueue.main.async { self?.took(session) }
    }
  }

  func handle(_ method: String, _ args: [String: Any], _ result: @escaping FlutterResult) {
    switch method {
    case "availability":
      result(availability())
    case "requestAccess":
      Task {
        let allowed = await self.authorised()
        await MainActor.run { result(allowed) }
      }
    case "accessAnswer":
      // HealthKit tells an app its share status, never its read status.
      switch store.authorizationStatus(for: HKObjectType.workoutType()) {
      case .sharingAuthorized: result("allowed")
      case .sharingDenied: result("refused")
      default: result("unasked")
      }
    case "status":
      result(status())
    case "start":
      guard let json = args["begin"] as? String, let data = json.data(using: .utf8),
        let message = LiveMessage(data: data), let id = message.id
      else { return result(false) }
      start(
        TrainActivity(name: args["activity"] as? String ?? "walking", indoor: args["indoor"] as? Bool ?? false),
        id: id, begin: data, result)
    case "cue":
      cue = (args["json"] as? String)?.data(using: .utf8)
      if let cue {
        send(cue)
        // And by the second road, for when the mirror is down: the watch keeps
        // the newer of the two.
        let watch = WCSession.default
        if WCSession.isSupported(), watch.activationState == .activated, watch.isReachable {
          watch.sendMessage([LiveMessage.cueKey: cue], replyHandler: nil, errorHandler: nil)
        }
      }
      result(nil)
    case "pause":
      session?.pause()
      result(nil)
    case "resume":
      session?.resume()
      result(nil)
    case "clear":
      send(LiveMessage(.clear).data)
      result(nil)
    case "end":
      var message = LiveMessage(.end)
      message.save = args["save"] as? Bool
      begin = nil
      cue = nil
      starting?.cancel()
      answer("ended")
      if let session {
        send(message.data)
        // The watch saves and ends once its session has stopped; this
        // stops it even if the message is lost.
        session.stopActivity(with: Date())
      } else if state == "starting" {
        id = nil
        by = nil
        state = "idle"
        tell()
      }
      // With the link down the watch is told when it returns.
      if ["running", "paused"].contains(state) { ending = message.data }
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func availability() -> String {
    guard WCSession.isSupported() else { return "noWatch" }
    let watch = WCSession.default
    guard watch.activationState == .activated, watch.isPaired else { return "noWatch" }
    return watch.isWatchAppInstalled ? "ready" : "noApp"
  }

  // Sharing workouts is what lets the watch app start one for this app and
  // mirror it here. Asked from Train, never at launch, and only while a type
  // of the set was never put to the person: after that the share answer is
  // read and no sheet shows (the watch app asks for the same set).
  private func authorised() async -> Bool {
    let workouts = HKObjectType.workoutType()
    let read: Set<HKObjectType> = [HKQuantityType(.heartRate), HKQuantityType(.activeEnergyBurned)]
    if (try? await store.statusForAuthorizationRequest(toShare: [workouts], read: read)) == .shouldRequest {
      try? await store.requestAuthorization(toShare: [workouts], read: read)
    }
    return store.authorizationStatus(for: workouts) == .sharingAuthorized
  }

  // Answers the start Dart waits on: true once the watch app opened, else
  // the reason it did not (Dart's LiveStartProblem). Later answers are dropped.
  private func answer(_ value: Any) {
    let result = pending
    pending = nil
    result?(value)
  }

  // Runs [then] after [seconds] unless the start for [id] has moved on.
  private func arm(_ seconds: TimeInterval, for id: String, _ then: @escaping () -> Void) {
    let wait = DispatchWorkItem { [weak self] in
      guard let self, self.id == id, self.state == "starting", self.session == nil else { return }
      then()
    }
    starting?.cancel()
    starting = wait
    DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: wait)
  }

  private func start(_ activity: TrainActivity, id: String, begin: Data, _ result: @escaping FlutterResult) {
    if self.id == id, session != nil, ["starting", "running", "paused"].contains(state) {
      return result(true)
    }
    answer("replaced")
    pending = result
    self.begin = begin
    cue = nil
    ending = nil
    self.id = id
    t0 = nil
    by = "phone"
    state = "starting"
    tell()
    // Armed before anything is awaited: whichever comes first, the deadline
    // or HealthKit's answer, settles the start.
    arm(Self.answerWait, for: id) { [weak self] in
      self?.answer("noAnswer")
      self?.gaveUp("noAnswer")
    }
    Task {
      // Dart asks for access first (requestAccess), so no Health sheet shows
      // here under the deadline.
      let allowed = await self.authorised()
      var launched = false
      var stillOurs = true
      if allowed {
        stillOurs = await MainActor.run { self.id == id && self.state == "starting" && self.pending != nil }
        if stillOurs {
          launched = (try? await self.store.startWatchApp(toHandle: HKWorkoutConfiguration(activity))) != nil
        }
      }
      await MainActor.run {
        guard stillOurs, self.id == id, self.state == "starting", self.pending != nil else { return }
        guard allowed else {
          self.answer("phoneHealth")
          return self.gaveUp("phoneHealth")
        }
        guard launched else {
          self.answer("notLaunched")
          return self.gaveUp("notLaunched")
        }
        self.answer(true)
        // The start handler is known not to fire on some pairs.
        self.arm(Self.startWait, for: id) { [weak self] in self?.gaveUp("noAnswer") }
      }
    }
  }

  // [why] is Dart's LiveStartProblem. Only a start the watch never answered
  // may still be running there, and say so later (askedFor).
  private func gaveUp(_ why: String) {
    starting?.cancel()
    starting = nil
    begin = nil
    cue = nil
    askedFor = why == "noAnswer" ? id : nil
    id = nil
    by = nil
    state = "idle"
    LiveEvents.shared.emit(["t": "fail", "why": why])
    tell()
  }

  func failed(_ data: Data) {
    guard let message = LiveMessage(data: data), message.kindRead == .failed,
      // The watch's id is a guess from today's list, so it is not compared:
      // a start from here waiting, and a fresh word, identify it.
      state == "starting", by == "phone", session == nil,
      // A user info can arrive long after: only a fresh word counts.
      let at = message.at, abs(Date().timeIntervalSince1970 - at) < 120
    else { return }
    let why = message.why == "health" ? "watchHealth" : "watchFailed"
    answer(why)
    gaveUp(why)
  }

  private func status() -> [String: Any] {
    var map: [String: Any] = ["t": "s", "st": state, "linked": session != nil]
    if let id { map["id"] = id }
    if let t0 { map["t0"] = t0 }
    if let by { map["by"] = by }
    return map
  }

  // Tells Dart the state when anything in it changed.
  private func tell() {
    let map = status()
    let now = map.compactMapValues { $0 as? AnyHashable }
    guard now != told else { return }
    told = now
    LiveEvents.shared.emit(map)
  }

  private func send(_ data: Data) {
    session?.sendToRemoteWorkoutSession(data: data) { _, _ in }
  }

  // A stopped session is not yet an ended workout: the watch saves it
  // first, and says how in its own message (took, .ended).
  private static func word(_ state: HKWorkoutSessionState) -> String? {
    switch state {
    case .running: return "running"
    case .paused: return "paused"
    default: return nil
    }
  }

  func ended(_ data: Data) {
    guard let message = LiveMessage(data: data), message.kindRead == .ended,
      let raw = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
      // Late word of an earlier workout says nothing about this one.
      let at = message.at, at > endedAt ?? 0, ["idle", "ended"].contains(state) || message.id == id
    else { return }
    took(message, raw: raw)
  }

  // A mirrored session from the watch: the first of a workout, or the next
  // after the link dropped. Each call brings a new object.
  private func took(_ mirrored: HKWorkoutSession) {
    session = mirrored
    mirrored.delegate = self
    starting?.cancel()
    starting = nil
    // The watch runs it: a start still waiting on startWatchApp reached it.
    answer(true)
    if let word = Self.word(mirrored.state) {
      state = word
    } else if [.notStarted, .prepared].contains(mirrored.state), state == "idle" || state == "ended" {
      // A workout the wrist started: whose it is comes in its first message.
      if begin == nil {
        id = nil
        t0 = nil
        by = nil
      }
      state = "starting"
    }
    send(LiveMessage(.hello).data)
    if let begin { send(begin) }
    if let cue { send(cue) }
    if let ending {
      send(ending)
      mirrored.stopActivity(with: Date())
    }
    tell()
  }

  private func took(_ message: LiveMessage, raw: [String: Any]) {
    if message.by == "watch", begin != nil, message.id != id {
      // The wrist started another session than the one asked for here.
      begin = nil
      cue = nil
    }
    if let id = message.id, id != self.id {
      self.id = id
      t0 = nil
    }
    if let t0 = message.t0 { self.t0 = t0 }
    if let by = message.by { self.by = by }
    if let word = message.st, ["starting", "running", "paused", "ended"].contains(word) { state = word }
    switch message.kindRead {
    case .mark:
      sound(message)
    case .vitals, .command, .stop:
      tell()
      LiveEvents.shared.emit(raw)
    case .ended:
      state = "ended"
      begin = nil
      cue = nil
      ending = nil
      starting?.cancel()
      guard message.at == nil || message.at != endedAt else { return tell() }
      endedAt = message.at
      LiveEvents.shared.emit(raw)
      tell()
    default:
      tell()
    }
  }

  func marked(_ data: Data) {
    guard let message = LiveMessage(data: data), message.id == nil || id == nil || message.id == id,
      let raw = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    else { return }
    switch message.kindRead {
    case .mark:
      sound(message)
    case .state:
      // The watch runs the workout with no mirror here: the state still
      // reaches Dart, which keeps sending cues, by the second road.
      starting?.cancel()
      answer(true)
      var message = message
      var raw = raw
      if message.id == nil, id == nil, let asked = askedFor {
        message.id = asked
        raw["id"] = asked
      }
      took(message, raw: raw)
    default:
      break
    }
  }

  // The watch's word that a step begins or is about to end: the sound and
  // the words for it, from the last cue sent, whose steps ahead name them.
  private func sound(_ message: LiveMessage) {
    guard let step = message.s, let word = message.w, let at = message.at,
      Date().timeIntervalSince1970 - at < 20,
      let data = cue, let cue = LiveMessage(data: data)?.cue
    else { return }
    StepSounds.shared.play(step: step, word: word, words: cue.words(for: step, soon: word == "soon"))
  }

  func workoutSession(
    _ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState,
    from fromState: HKWorkoutSessionState, date: Date
  ) {
    DispatchQueue.main.async {
      guard workoutSession === self.session else { return }
      if let word = Self.word(toState) {
        self.state = word
        self.tell()
      } else if toState == .ended {
        self.ending = nil
        // The watch's own message says how it ended and normally comes
        // first; this is for when it does not come.
        let id = self.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
          guard self.id == id, ["starting", "running", "paused"].contains(self.state) else { return }
          self.state = "ended"
          self.tell()
        }
      }
    }
  }

  func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
    NSLog("Penchant: the mirrored workout failed: %@", error.localizedDescription)
  }

  func workoutSession(_ workoutSession: HKWorkoutSession, didReceiveDataFromRemoteWorkoutSession data: [Data]) {
    let messages: [(LiveMessage, [String: Any])] = data.compactMap { one in
      guard let message = LiveMessage(data: one),
        let raw = (try? JSONSerialization.jsonObject(with: one)) as? [String: Any]
      else { return nil }
      return (message, raw)
    }
    DispatchQueue.main.async {
      guard workoutSession === self.session else { return }
      for (message, raw) in messages { self.took(message, raw: raw) }
    }
  }

  // The watch ended the workout, or the link dropped: after a drop the watch
  // reconnects and the start handler brings a new session.
  func workoutSession(_ workoutSession: HKWorkoutSession, didDisconnectFromRemoteDeviceWithError error: Error?) {
    DispatchQueue.main.async {
      guard workoutSession === self.session else { return }
      self.session = nil
      self.tell()
    }
  }
}
