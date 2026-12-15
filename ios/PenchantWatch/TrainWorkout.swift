import Foundation
import HealthKit
import SwiftUI
import UserNotifications
import WatchConnectivity
import WatchKit

// A Train session as a workout on the watch: the HKWorkoutSession and its
// live builder, mirrored to the iPhone so Penchant's player there follows
// it. The watch owns the workout: it records and saves it to Health, checks
// the stop ceiling itself, and sends the heart rate every few seconds; the
// iPhone sends the step to show (TrainCue) and may pause, resume or end it.
// Every message is small JSON (LiveMessage), handed to
// sendToRemoteWorkoutSession without waiting on it: the link drops and comes
// back, and the workout never depends on it.
@MainActor
final class TrainWorkout: NSObject, ObservableObject {
  static let shared = TrainWorkout()

  enum Problem: Equatable {
    // Health access for workouts was not given on this watch.
    case health
    case failed
  }

  // Today's sessions from the iPhone.
  @Published private(set) var sessions: [TrainToday.Session] = []
  // The iPhone has sent today's list, even an empty one.
  @Published private(set) var heard = false
  // The workout under way, and nil with none.
  @Published private(set) var face: TrainFace?
  @Published private(set) var summary: TrainSummary?
  @Published private(set) var problem: Problem?

  // Readings go to the iPhone no more often than this.
  private static let sendEvery: TimeInterval = 3
  // A workout ended from the wrist sooner than this was a mis-tap: not saved.
  private static let worthSaving: TimeInterval = 60

  private let store = HKHealthStore()
  private var session: HKWorkoutSession?
  private var builder: HKLiveWorkoutBuilder?
  private var active: TrainActive?
  private var ceiling = StopCeiling()
  private var lastSent = Date.distantPast
  private var mirrorTries = 0
  private var finishing = false
  private var live = true
  // The step the wrist last felt begin, and the one it was last warned of.
  private var felt: String?
  private var warned: String?
  private var beat: Task<Void, Never>?

  // MARK: Today's list

  func reload(now: Date = Date()) {
    guard live else { return }
    let today = WatchStore.train
    heard = today?.isFor(now) == true
    sessions = today?.current(now) ?? []
  }

  func take(_ today: TrainToday?) {
    WatchStore.train = today
    reload()
  }

  // MARK: Starting

  // A tap on one of today's sessions.
  func start(_ planned: TrainToday.Session) {
    guard face == nil else { return }
    let activity = TrainActivity(kind: planned.kind, activity: planned.activity)
    let meta = TrainActive(
      id: planned.id, title: planned.title, kind: planned.kind, ceiling: planned.stop, max: WatchStore.train?.max,
      by: "watch")
    Task { await begin(HKWorkoutConfiguration(activity), meta) }
  }

  // The iPhone's player asked for it (startWatchApp). Which session it is
  // follows in the iPhone's first message; until then it is the one of
  // today's that runs as this activity, when there is exactly one.
  func start(_ configuration: HKWorkoutConfiguration) {
    guard face == nil else {
      sendState()
      return
    }
    let today = WatchStore.train
    let matches = (today?.current(Date()) ?? []).filter {
      HKWorkoutConfiguration(TrainActivity(kind: $0.kind, activity: $0.activity)).activityType
        == configuration.activityType
    }
    let guess = matches.count == 1 ? matches[0] : nil
    let strength = configuration.activityType == .traditionalStrengthTraining
    let meta = TrainActive(
      id: guess?.id, title: guess?.title ?? (strength ? "Strength" : "Workout"),
      kind: guess?.kind ?? (strength ? "strength" : "easy"), ceiling: guess?.stop, max: today?.max, by: "phone")
    Task { await begin(configuration, meta) }
  }

  // The app was relaunched with a workout still running.
  func recover() {
    store.recoverActiveWorkoutSession { session, _ in
      Task { @MainActor in
        guard let session else {
          WatchStore.trainActive = nil
          return
        }
        self.adopt(session)
      }
    }
  }

  // The sheet shows only while a type of this set was never put to the
  // wearer (watchOS 6 and later show it here on the watch); after that the
  // share answer is read, never asked again. The iPhone asks for the same set
  // (LiveWorkoutChannel.swift).
  private func authorised() async -> Bool {
    guard HKHealthStore.isHealthDataAvailable() else { return false }
    let workouts = HKObjectType.workoutType()
    let read: Set<HKObjectType> = [HKQuantityType(.heartRate), HKQuantityType(.activeEnergyBurned)]
    if (try? await store.statusForAuthorizationRequest(toShare: [workouts], read: read)) == .shouldRequest {
      try? await store.requestAuthorization(toShare: [workouts], read: read)
    }
    return store.authorizationStatus(for: workouts) == .sharingAuthorized
  }

  private func begin(_ configuration: HKWorkoutConfiguration, _ meta: TrainActive) async {
    summary = nil
    problem = nil
    face = TrainFace(phase: .starting, title: meta.title, kind: meta.kind, max: meta.max, ceiling: meta.ceiling)
    guard await authorised() else {
      face = nil
      problem = .health
      failed("health", meta)
      return
    }
    do {
      let session = try HKWorkoutSession(healthStore: store, configuration: configuration)
      let builder = session.associatedWorkoutBuilder()
      builder.dataSource = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: configuration)
      session.delegate = self
      builder.delegate = self
      hold(session, builder, meta)
      session.prepare()
      // Mirroring asked for before the session is prepared fails on
      // iOS and watchOS 26 (Apple's forum thread 804276).
      await reached(.prepared, within: 3)
      mirror()
      let start = Date()
      session.startActivity(with: start)
      try await builder.beginCollection(at: start)
      face?.started = start
      if face?.phase == .starting { face?.phase = .running }
      WKInterfaceDevice.current().play(.start)
      sendState()
    } catch {
      session?.end()
      drop()
      problem = .failed
      failed("failed", meta)
    }
  }

  // Tells the iPhone that the start it asked for (startWatchApp) did not
  // begin, so its player says why instead of waiting out its deadline. No
  // session exists to mirror, so WatchConnectivity carries it: a message while
  // the iPhone is reachable, else a user info, which the iPhone ignores once
  // stale. An iPhone app from before this drops the key.
  private func failed(_ why: String, _ meta: TrainActive) {
    guard meta.by == "phone", WCSession.isSupported() else { return }
    var message = LiveMessage(.failed)
    message.id = meta.id
    message.why = why
    message.at = Date().timeIntervalSince1970
    let payload: [String: Any] = [LiveMessage.failedKey: message.data]
    Task { @MainActor in
      let link = WCSession.default
      // Opened by the iPhone, the app may still be activating its session.
      for _ in 0..<30 where link.activationState != .activated {
        try? await Task.sleep(nanoseconds: 100_000_000)
      }
      guard link.activationState == .activated else { return }
      guard link.isReachable else {
        link.transferUserInfo(payload)
        return
      }
      link.sendMessage(payload, replyHandler: nil) { _ in
        DispatchQueue.main.async { link.transferUserInfo(payload) }
      }
    }
  }

  private func adopt(_ session: HKWorkoutSession) {
    let builder = session.associatedWorkoutBuilder()
    builder.dataSource = HKLiveWorkoutDataSource(
      healthStore: store, workoutConfiguration: session.workoutConfiguration)
    session.delegate = self
    builder.delegate = self
    let strength = session.workoutConfiguration.activityType == .traditionalStrengthTraining
    let meta =
      WatchStore.trainActive
      ?? TrainActive(
        id: nil, title: strength ? "Strength" : "Workout", kind: strength ? "strength" : "easy", ceiling: nil,
        max: WatchStore.train?.max, by: "watch")
    hold(session, builder, meta)
    var face = TrainFace(phase: .running, title: meta.title, kind: meta.kind, max: meta.max, ceiling: meta.ceiling)
    if session.state == .paused {
      face.phase = .paused
      face.held = builder.elapsedTime
    } else {
      face.started = Date().addingTimeInterval(-builder.elapsedTime)
    }
    self.face = face
    mirror()
  }

  private func hold(_ session: HKWorkoutSession, _ builder: HKLiveWorkoutBuilder, _ meta: TrainActive) {
    self.session = session
    self.builder = builder
    active = meta
    WatchStore.trainActive = meta
    ceiling = StopCeiling(ceiling: meta.ceiling)
    mirrorTries = 0
    finishing = false
    lastSent = .distantPast
    felt = nil
    warned = nil
    beat?.cancel()
    beat = Task { [weak self] in
      while !Task.isCancelled {
        self?.feel(Date())
        try? await Task.sleep(nanoseconds: 500_000_000)
      }
    }
  }

  private func drop() {
    beat?.cancel()
    beat = nil
    session = nil
    builder = nil
    active = nil
    face = nil
    WatchStore.trainActive = nil
  }

  private func reached(_ state: HKWorkoutSessionState, within seconds: Double) async {
    for _ in 0..<Int(seconds * 10) {
      if session?.state == state { return }
      try? await Task.sleep(nanoseconds: 100_000_000)
    }
  }

  // MARK: The link to the iPhone

  private func mirror() {
    guard let session, [.prepared, .running, .paused].contains(session.state) else { return }
    mirrorTries += 1
    session.startMirroringToCompanionDevice { [weak self] started, _ in
      Task { @MainActor in
        guard let self, self.session === session, !self.finishing else { return }
        if started {
          self.face?.linked = true
          self.sendState()
        } else if self.mirrorTries < 6 {
          try? await Task.sleep(nanoseconds: 5_000_000_000)
          if self.session === session, self.face?.linked == false { self.mirror() }
        }
      }
    }
  }

  private func send(_ message: LiveMessage) {
    guard let session, session.state != .notStarted, mirrorTries > 0 else { return }
    var message = message
    message.id = active?.id
    session.sendToRemoteWorkoutSession(data: message.data) { _, _ in }
  }

  private func stateWord() -> String {
    switch face?.phase {
    case .running: return "running"
    case .paused: return "paused"
    case .saving: return "ended"
    default: return "starting"
    }
  }

  private func stamp(_ message: inout LiveMessage) {
    message.st = stateWord()
    message.t0 = builder?.startDate?.timeIntervalSince1970
    message.by = active?.by
  }

  private func sendState() {
    var message = LiveMessage(.state)
    stamp(&message)
    message.at = Date().timeIntervalSince1970
    message.ceiling = ceiling.ceiling
    send(message)
    if face?.linked != true { relay(message, LiveMessage.stateKey) }
  }

  // By WatchConnectivity, which wakes the iPhone app in the background, the
  // mirror or no mirror.
  private func relay(_ message: LiveMessage, _ key: String) {
    guard WCSession.isSupported(), WCSession.default.activationState == .activated, WCSession.default.isReachable
    else { return }
    var message = message
    message.id = active?.id
    WCSession.default.sendMessage([key: message.data], replyHandler: nil, errorHandler: nil)
  }

  private func say(_ command: LiveMessage.Command) {
    var message = LiveMessage(.command)
    message.c = command.rawValue
    message.at = Date().timeIntervalSince1970
    send(message)
  }

  private func took(_ message: LiveMessage) {
    face?.linked = true
    switch message.kindRead {
    case .hello:
      sendState()
    case .begin:
      guard var meta = active else { return }
      meta.id = message.id ?? meta.id
      meta.title = message.title ?? meta.title
      meta.kind = message.kind ?? meta.kind
      meta.ceiling = message.ceiling
      meta.max = message.max ?? meta.max
      active = meta
      WatchStore.trainActive = meta
      ceiling.ceiling = meta.ceiling
      face?.title = meta.title
      face?.kind = meta.kind
      face?.ceiling = meta.ceiling
      face?.max = meta.max
      sendState()
    case .cue:
      take(cue: message.cue)
    case .end:
      Task { await finish(save: message.save) }
    case .clear:
      face?.stopped = nil
    default:
      break
    }
  }

  // A cue from the iPhone, by the mirror or by WatchConnectivity: the
  // second road, for when the mirror is down. The newer of the two stands.
  private func take(cue: TrainCue?) {
    guard let cue, face != nil, cue.n >= face?.cue?.n ?? .min else { return }
    face?.cue = cue
    feel(Date())
  }

  func took(linked message: LiveMessage) {
    guard message.kindRead == .cue, message.id == nil || message.id == active?.id else { return }
    take(cue: message.cue)
  }

  // Twice a second, and at each cue: the wrist feels each step begin and,
  // a few seconds before a timed one ends, a lighter warning; the iPhone is
  // told of both (marks) so it can sound them. The watch keeps time itself
  // through the steps ahead while the iPhone sleeps.
  private func feel(_ now: Date) {
    guard let face, face.phase == .running, face.stopped == nil, !finishing, let shown = face.shown(now) else {
      return
    }
    let step = shown.s ?? "\(shown.title)|\(shown.label ?? "")|\(shown.set ?? 0)"
    let taps = shown.taps != false
    guard let felt else {
      // The first step: the start's own tap has just played.
      self.felt = step
      return
    }
    if step != felt {
      self.felt = step
      warned = nil
      // The session's end has its own tap as the workout saves.
      if taps, step != "end" { TrainTaps.step() }
      mark(step, "now")
    } else if warned != step, let end = shown.endDate, let total = shown.total, total >= TrainTaps.warnMinimum {
      let left = end.timeIntervalSince(now)
      guard left > 0, left <= TrainTaps.warnBefore else { return }
      warned = step
      if taps { TrainTaps.soon() }
      mark(step, "soon")
    }
  }

  private func mark(_ step: String, _ word: String) {
    var message = LiveMessage(.mark)
    message.s = step
    message.w = word
    message.at = Date().timeIntervalSince1970
    send(message)
    // The iPhone sounds each mark once, whichever road brings it first.
    relay(message, LiveMessage.markKey)
  }

  // The clock stops: the step shown is held with its seconds left, so the
  // watch does not move on through steps not reached while the iPhone
  // sleeps. A newer cue from the iPhone replaces it.
  private func freeze(_ now: Date) {
    guard var cue = face?.cue?.shown(at: now), cue.paused != true else { return }
    if let end = cue.endDate {
      cue.left = max(0, Int(end.timeIntervalSince(now).rounded(.up)))
      cue.ends = nil
    }
    cue.paused = true
    face?.cue = cue
  }

  private func thaw(_ now: Date) {
    guard var cue = face?.cue, cue.paused == true else { return }
    if let left = cue.left {
      cue.ends = now.addingTimeInterval(TimeInterval(left)).timeIntervalSince1970
      cue.left = nil
    }
    cue.paused = nil
    face?.cue = cue
  }

  // MARK: The wrist

  func pause() {
    session?.pause()
    say(.pause)
    WKInterfaceDevice.current().play(.click)
  }

  func resume() {
    session?.resume()
    say(.resume)
    WKInterfaceDevice.current().play(.click)
  }

  func done() {
    say(.done)
    WKInterfaceDevice.current().play(.click)
  }

  func next() {
    say(.next)
    WKInterfaceDevice.current().play(.click)
  }

  func end() {
    say(.end)
    Task { await finish(save: nil) }
  }

  // The wearer's answer to the stop screen. The watch never ends a workout
  // by itself: the screen stays until this, End, or the iPhone's word.
  func carryOn() {
    face?.stopped = nil
    say(.resume)
  }

  // A workout is running with the steps from the iPhone and the taps on.
  var cueing: Bool { face?.cue != nil && face?.cue?.taps != false }

  func dismissSummary() {
    summary = nil
  }

  func dismissProblem() {
    problem = nil
  }

  // MARK: Readings

  private func collected(bpm: Double?, at: Date?, kcal: Double?, heartIsNew: Bool) {
    guard face != nil, !finishing else { return }
    face?.kcal = kcal
    guard let bpm, let at, bpm > 0 else { return }
    let whole = Int(bpm.rounded())
    face?.bpm = whole
    guard heartIsNew else { return }
    if face?.phase == .running, let mean = ceiling.add(bpm: whole, at: at) {
      breached(mean, at: at)
    }
    let now = Date()
    guard now.timeIntervalSince(lastSent) >= Self.sendEvery else { return }
    lastSent = now
    var message = LiveMessage(.vitals)
    message.at = at.timeIntervalSince1970
    message.bpm = whole
    message.kcal = kcal.map { ($0 * 10).rounded() / 10 }
    stamp(&message)
    send(message)
  }

  private func breached(_ mean: Int, at: Date) {
    face?.stopped = mean
    var message = LiveMessage(.stop)
    message.bpm = mean
    message.at = at.timeIntervalSince1970
    message.ceiling = ceiling.ceiling
    send(message)
    Task {
      // Three strong taps, then one every 10 seconds while the rate stays
      // over the ceiling and the screen is unanswered.
      for _ in 0..<3 {
        WKInterfaceDevice.current().play(.failure)
        try? await Task.sleep(nanoseconds: 900_000_000)
      }
      while face?.stopped != nil {
        try? await Task.sleep(nanoseconds: 10_000_000_000)
        guard face?.stopped != nil, let limit = ceiling.ceiling, (face?.bpm ?? 0) >= limit else { continue }
        WKInterfaceDevice.current().play(.notification)
      }
    }
  }

  // MARK: Ending

  // Apple's order (Running workout sessions): stop the activity, end the
  // collection once the session has stopped, save, then end the session.
  private func finish(save wanted: Bool?) async {
    guard let session, let builder, !finishing else { return }
    finishing = true
    face?.phase = .saving
    face?.stopped = nil
    let now = Date()
    if session.state == .running || session.state == .paused {
      session.stopActivity(with: now)
      await reached(.stopped, within: 3)
    }
    let seconds = builder.elapsedTime
    let save = wanted ?? (seconds >= Self.worthSaving)
    let perMinute = HKUnit.count().unitDivided(by: .minute())
    let heart = builder.statistics(for: HKQuantityType(.heartRate))
    let avg = heart?.averageQuantity()?.doubleValue(for: perMinute)
    let peak = heart?.maximumQuantity()?.doubleValue(for: perMinute)
    let kcal = builder.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?
      .doubleValue(for: .kilocalorie())
    var outcome: TrainSummary.Outcome = wanted == false ? .discarded : .short
    do {
      if save {
        // How the iPhone tells this workout from one the Workout app saved.
        var metadata: [String: Any] = [HKMetadataKeyWorkoutBrandName: "Penchant"]
        if let id = active?.id { metadata[TrainWorkoutMark.sessionKey] = id }
        try await builder.addMetadata(metadata)
      }
      try await builder.endCollection(at: now)
      if save {
        outcome = try await builder.finishWorkout() != nil ? .saved : .failed
      } else {
        builder.discardWorkout()
      }
    } catch {
      outcome = save ? .failed : outcome
    }
    let saved = outcome == .saved
    var message = LiveMessage(.ended)
    stamp(&message)
    message.at = now.timeIntervalSince1970
    message.save = saved
    message.secs = seconds.rounded()
    message.avg = avg.map { Int($0.rounded()) }
    message.peak = peak.map { Int($0.rounded()) }
    message.kcal = kcal.map { ($0 * 10).rounded() / 10 }
    message.st = "ended"
    message.id = active?.id
    send(message)
    // And by the slower road that always arrives: the mirror may be down.
    if WCSession.isSupported(), WCSession.default.activationState == .activated {
      WCSession.default.transferUserInfo([LiveMessage.endedKey: message.data])
    }
    session.end()
    session.stopMirroringToCompanionDevice { _, _ in }
    let title = active?.title ?? face?.title ?? ""
    drop()
    summary = TrainSummary(
      title: title, outcome: outcome, seconds: seconds, avg: avg.map { Int($0.rounded()) },
      peak: peak.map { Int($0.rounded()) }, kcal: kcal)
    WKInterfaceDevice.current().play(saved ? .success : .stop)
  }

  private func changed(_ changed: HKWorkoutSession, to state: HKWorkoutSessionState) {
    guard changed === session, !finishing else { return }
    switch state {
    case .running:
      face?.started = Date().addingTimeInterval(-(builder?.elapsedTime ?? 0))
      if face?.phase == .paused { thaw(Date()) }
      face?.phase = .running
      // The start did not see the session prepared in time.
      if mirrorTries == 0 { mirror() }
    case .paused:
      face?.held = builder?.elapsedTime ?? 0
      freeze(Date())
      face?.phase = .paused
    case .stopped:
      // The iPhone stopped it. Its word on whether to save travels beside
      // the stop and may land after it.
      Task {
        try? await Task.sleep(nanoseconds: 1_500_000_000)
        await finish(save: nil)
      }
      return
    case .ended:
      // Another app's workout took the watch.
      Task { await finish(save: nil) }
      return
    default:
      return
    }
    sendState()
  }
}

extension TrainWorkout: HKWorkoutSessionDelegate {
  nonisolated func workoutSession(
    _ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState,
    from fromState: HKWorkoutSessionState, date: Date
  ) {
    Task { @MainActor in changed(workoutSession, to: toState) }
  }

  nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
    Task { @MainActor in
      guard workoutSession === session else { return }
      await finish(save: nil)
    }
  }

  nonisolated func workoutSession(
    _ workoutSession: HKWorkoutSession, didReceiveDataFromRemoteWorkoutSession data: [Data]
  ) {
    let messages = data.compactMap { LiveMessage(data: $0) }
    Task { @MainActor in
      guard workoutSession === session else { return }
      for message in messages { took(message) }
    }
  }

  nonisolated func workoutSession(
    _ workoutSession: HKWorkoutSession, didDisconnectFromRemoteDeviceWithError error: Error?
  ) {
    Task { @MainActor in
      guard workoutSession === session, !finishing else { return }
      face?.linked = false
      // The system reconnects by itself; on 26 it sometimes does not, so ask
      // again after a moment if nothing has been heard.
      try? await Task.sleep(nanoseconds: 5_000_000_000)
      if workoutSession === session, face?.linked == false, mirrorTries < 6 { mirror() }
    }
  }
}

extension TrainWorkout: HKLiveWorkoutBuilderDelegate {
  nonisolated func workoutBuilder(
    _ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>
  ) {
    let heartType = HKQuantityType(.heartRate)
    let heart = workoutBuilder.statistics(for: heartType)
    let bpm = heart?.mostRecentQuantity()?.doubleValue(for: HKUnit.count().unitDivided(by: .minute()))
    let at = heart?.mostRecentQuantityDateInterval()?.end
    let kcal = workoutBuilder.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?
      .doubleValue(for: .kilocalorie())
    let heartIsNew = collectedTypes.contains(heartType)
    Task { @MainActor in collected(bpm: bpm, at: at, kcal: kcal, heartIsNew: heartIsNew) }
  }

  nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}
}

// The wrist's own language for a session's steps, apart from every system
// alert: three rising taps as a step begins, two light clicks a few seconds
// before a timed one ends. Each is under a second, since a haptic pauses the
// heart-rate sensor while it plays.
enum TrainTaps {
  static let warnBefore: TimeInterval = 5
  // Apart enough that the three taps stay three on the wrist.
  static let stepGap: TimeInterval = 0.35
  // Steps shorter than this get no warning: it would land on their start.
  static let warnMinimum = 15

  @MainActor static func step() {
    play([.directionUp, .directionUp, .directionUp], every: TrainTaps.stepGap)
  }

  @MainActor static func soon() {
    play([.click, .click], every: 0.2)
  }

  @MainActor private static func play(_ taps: [WKHapticType], every gap: TimeInterval) {
    for (i, tap) in taps.enumerated() {
      DispatchQueue.main.asyncAfter(deadline: .now() + gap * Double(i)) {
        WKInterfaceDevice.current().play(tap)
      }
    }
  }
}

// HealthKit hands a workout to the app through its delegate: the iPhone's
// start (startWatchApp), and a relaunch with a workout still running. It is
// also the notification centre's delegate: the iPhone's step alerts reach
// the watch while the iPhone is locked, and during a workout the watch taps
// each step itself, so those stay quiet here.
final class WatchAppDelegate: NSObject, WKApplicationDelegate, UNUserNotificationCenterDelegate {
  func applicationDidFinishLaunching() {
    UNUserNotificationCenter.current().delegate = self
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification
  ) async -> UNNotificationPresentationOptions {
    let step = notification.request.content.threadIdentifier == "train-player"
    let cueing = await MainActor.run { TrainWorkout.shared.cueing }
    return step && cueing ? [] : [.banner, .sound, .list]
  }

  func handle(_ workoutConfiguration: HKWorkoutConfiguration) {
    Task { @MainActor in TrainWorkout.shared.start(workoutConfiguration) }
  }

  func handleActiveWorkoutRecovery() {
    Task { @MainActor in TrainWorkout.shared.recover() }
  }
}

#if DEBUG
  // `-penchantDemo train-list|train-empty|train-running|train-set|train-paused|
  // train-open|train-stop|train-saved` shows Train with made-up values and
  // no session, for screenshots.
  extension TrainWorkout {
    func demo(_ name: String) -> Bool {
      guard name.hasPrefix("train-") else { return false }
      live = false
      heard = true
      let demo = TrainDemo.self
      sessions = name == "train-empty" ? [] : demo.sessions
      switch name {
      case "train-running": face = demo.running()
      case "train-set": face = demo.set()
      case "train-paused": face = demo.paused()
      case "train-open": face = demo.open()
      case "train-stop": face = demo.stop()
      case "train-saved": summary = demo.summary
      default: break
      }
      return true
    }
  }
#endif
