import AudioToolbox
import CryptoKit
import Flutter
import Foundation
import HealthKit
import SwiftUI
import UIKit
import UserNotifications

#if canImport(WorkoutKit)
  @preconcurrency import WorkoutKit
#endif

// The Dart side is lib/train/watch_workouts.dart, which sends each session as
// a plain map with heart-rate ranges already in beats per minute. Runner
// targets iOS 15 and weak-links WorkoutKit, so every WorkoutKit symbol stays
// behind iOS 17 availability.
enum WorkoutChannel {
  static let channelName = "com.screendead.penchant/workouts"

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { call, result in
      // The session player's (lib/train/player/player_effects.dart), on every
      // iOS the app supports, so ahead of WorkoutKit's availability check.
      switch call.method {
      case "keepAwake":
        let args = call.arguments as? [String: Any]
        UIApplication.shared.isIdleTimerDisabled = args?["on"] as? Bool ?? false
        result(nil)
        return
      case "chime":
        let args = call.arguments as? [String: Any]
        let id = SystemSoundID((args?["id"] as? NSNumber)?.uint32Value ?? 1057)
        AudioServicesPlaySystemSound(id)
        if args?["twice"] as? Bool == true {
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { AudioServicesPlaySystemSound(id) }
        }
        result(nil)
        return
      case "sessionCue", "sessionEnd", "stepAlerts", "standing":
        PlayerCues.handle(call, result: result)
        return
      default:
        break
      }
      #if canImport(WorkoutKit)
        if #available(iOS 17.0, *) {
          WorkoutBridge.handle(call, result: result)
          return
        }
      #endif
      if call.method == "isAvailable" {
        result(false)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

#if canImport(WorkoutKit)
  @available(iOS 17.0, *)
  private enum WorkoutBridge {
    // Plan UUIDs are derived from the session id, so the same session keeps
    // its plan across reschedules; this maps them back for completedIds.
    private static let idsKey = "trainWatchPlanIds"
    private static let namespace = UUID(uuidString: "6B1F3C52-8E0A-4D47-9A35-2C7E5B9D1F60")!
    private static let store = HKHealthStore()
    private static var previewHost: UIViewController?

    static func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
      let args = call.arguments as? [String: Any] ?? [:]
      Task { @MainActor in
        switch call.method {
        case "isAvailable":
          result(WorkoutScheduler.isSupported)
        case "requestAccess":
          result(await authorized(asking: true))
        case "scheduleWeek":
          let sessions = args["sessions"] as? [[String: Any]] ?? []
          await scheduleWeek(sessions)
          result(nil)
        case "preview":
          guard let session = args["session"] as? [String: Any], let built = plan(for: session) else {
            return result(FlutterError(code: "unsupported", message: "No Watch workout for this session", details: nil))
          }
          remember([(built.plan.id, built.id)])
          result(present(built.plan))
        case "completedIds":
          let since = Date(timeIntervalSince1970: ((args["since"] as? NSNumber)?.doubleValue ?? 0) / 1000)
          result(Array(await completedIds(since: since)))
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }

    // MARK: Scheduling

    private struct Built {
      let id: String
      let plan: WorkoutPlan
      let date: DateComponents
    }

    @MainActor
    private static func scheduleWeek(_ sessions: [[String: Any]]) async {
      guard await authorized(asking: false) else { return }
      let wanted = Array(sessions.compactMap(plan(for:)).prefix(WorkoutScheduler.maxAllowedScheduledWorkoutCount))
      let scheduler = WorkoutScheduler.shared
      let existing = await scheduler.scheduledWorkouts
      for old in existing
      where !wanted.contains(where: { $0.plan == old.plan && sameMinute($0.date, old.date) }) {
        await scheduler.remove(old.plan, at: old.date)
      }
      remember(wanted.map { ($0.plan.id, $0.id) })
      for new in wanted
      where !existing.contains(where: { $0.plan == new.plan && sameMinute($0.date, new.date) }) {
        await scheduler.schedule(new.plan, at: new.date)
      }
    }

    // Off the main actor: AuthorizationState is not Sendable.
    private static func authorized(asking: Bool) async -> Bool {
      guard WorkoutScheduler.isSupported else { return false }
      var state = await WorkoutScheduler.shared.authorizationState
      if asking && state == .notDetermined {
        state = await WorkoutScheduler.shared.requestAuthorization()
      }
      return state == .authorized
    }

    private static func sameMinute(_ a: DateComponents, _ b: DateComponents) -> Bool {
      a.year == b.year && a.month == b.month && a.day == b.day && a.hour == b.hour && a.minute == b.minute
    }

    private static func plan(for session: [String: Any]) -> Built? {
      guard let id = session["id"] as? String, let kind = session["kind"] as? String,
        let at = session["at"] as? [String: Any]
      else { return nil }
      let strength = kind == "strength"
      let activity = strength ? HKWorkoutActivityType.traditionalStrengthTraining : activityType(session["activity"] as? String)
      let location: HKWorkoutSessionLocationType =
        strength || [.elliptical, .rowing, .stairClimbing].contains(activity) ? .indoor : .unknown
      let title = session["title"] as? String
      let workout: WorkoutPlan.Workout
      if CustomWorkout.supportsActivity(activity) {
        let warmup = (session["warmup"] as? [[String: Any]] ?? []).compactMap {
          step($0, activity: activity, location: location)
        }
        let cooldown = (session["cooldown"] as? [[String: Any]] ?? []).compactMap {
          step($0, activity: activity, location: location)
        }
        var blocks: [IntervalBlock] = []
        // CustomWorkout takes one warm-up and one cool-down step; a longer
        // warm-up or cool-down runs as its own block.
        if warmup.count > 1 { blocks.append(IntervalBlock(steps: warmup.map { IntervalStep($0.purpose, step: $0.step) })) }
        for group in session["groups"] as? [[String: Any]] ?? [] {
          let steps = (group["steps"] as? [[String: Any]] ?? []).compactMap {
            step($0, activity: activity, location: location)
          }
          guard !steps.isEmpty else { continue }
          let iterations = max(1, (group["iterations"] as? NSNumber)?.intValue ?? 1)
          blocks.append(
            IntervalBlock(steps: steps.map { IntervalStep($0.purpose, step: $0.step) }, iterations: iterations))
        }
        if cooldown.count > 1 { blocks.append(IntervalBlock(steps: cooldown.map { IntervalStep($0.purpose, step: $0.step) })) }
        workout = .custom(
          CustomWorkout(
            activity: activity, location: location, displayName: title,
            warmup: warmup.count == 1 ? warmup[0].step : nil, blocks: blocks,
            cooldown: cooldown.count == 1 ? cooldown[0].step : nil))
      } else if SingleGoalWorkout.supportsActivity(activity) {
        let minutes = (session["minutes"] as? NSNumber)?.doubleValue ?? 0
        let timed = WorkoutGoal.time(minutes, .minutes)
        let goal =
          minutes > 0 && SingleGoalWorkout.supportsGoal(timed, activity: activity, location: location) ? timed : .open
        workout = .goal(SingleGoalWorkout(activity: activity, location: location, goal: goal))
      } else {
        return nil
      }
      var date = DateComponents()
      date.year = (at["year"] as? NSNumber)?.intValue
      date.month = (at["month"] as? NSNumber)?.intValue
      date.day = (at["day"] as? NSNumber)?.intValue
      date.hour = (at["hour"] as? NSNumber)?.intValue
      date.minute = (at["minute"] as? NSNumber)?.intValue
      return Built(id: id, plan: WorkoutPlan(workout, id: uuid(for: id)), date: date)
    }

    private static func step(
      _ map: [String: Any], activity: HKWorkoutActivityType, location: HKWorkoutSessionLocationType
    ) -> (purpose: IntervalStep.Purpose, step: WorkoutStep)? {
      var goal = WorkoutGoal.open
      if let seconds = (map["seconds"] as? NSNumber)?.doubleValue, seconds > 0 {
        goal = .time(seconds, .seconds)
      }
      guard CustomWorkout.supportsGoal(goal, activity: activity, location: location) else { return nil }
      var alert: (any WorkoutAlert)?
      if let low = (map["bpmLow"] as? NSNumber)?.doubleValue,
        let high = (map["bpmHigh"] as? NSNumber)?.doubleValue, low > 0, high >= low
      {
        let range = HeartRateRangeAlert.heartRate(low...high)
        // An alert the activity cannot carry is dropped; the step still runs.
        if CustomWorkout.supportsAlert(range, activity: activity, location: location) { alert = range }
      }
      let name = map["name"] as? String
      let workoutStep: WorkoutStep
      if #available(iOS 18.0, *) {
        workoutStep = WorkoutStep(goal: goal, alert: alert, displayName: name)
      } else {
        workoutStep = WorkoutStep(goal: goal, alert: alert)
      }
      return (map["purpose"] as? String == "recovery" ? .recovery : .work, workoutStep)
    }

    private static func activityType(_ name: String?) -> HKWorkoutActivityType {
      switch name {
      case "running": return .running
      case "cycling": return .cycling
      case "elliptical": return .elliptical
      case "rowing": return .rowing
      case "stairs": return .stairClimbing
      default: return .walking
      }
    }

    // A name-based UUID (version 5, SHA-1) of the session id.
    private static func uuid(for id: String) -> UUID {
      var data = withUnsafeBytes(of: namespace.uuid) { Data($0) }
      data.append(Data(id.utf8))
      var bytes = Array(Insecure.SHA1.hash(data: data).prefix(16))
      bytes[6] = (bytes[6] & 0x0F) | 0x50
      bytes[8] = (bytes[8] & 0x3F) | 0x80
      return UUID(
        uuid: (
          bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
          bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]
        ))
    }

    // Keeps the last 90 days of ids; each id starts with its yyyy-MM-dd day.
    private static func remember(_ pairs: [(UUID, String)]) {
      var map = UserDefaults.standard.dictionary(forKey: idsKey) as? [String: String] ?? [:]
      for (uuid, id) in pairs { map[uuid.uuidString] = id }
      let formatter = DateFormatter()
      formatter.calendar = Calendar(identifier: .gregorian)
      formatter.locale = Locale(identifier: "en_US_POSIX")
      formatter.dateFormat = "yyyy-MM-dd"
      let cutoff = formatter.string(from: Date().addingTimeInterval(-90 * 86_400))
      map = map.filter { String($0.value.prefix(10)) >= cutoff }
      UserDefaults.standard.set(map, forKey: idsKey)
    }

    // MARK: Completion

    @MainActor
    private static func completedIds(since: Date) async -> Set<String> {
      let known = UserDefaults.standard.dictionary(forKey: idsKey) as? [String: String] ?? [:]
      var done = Set<UUID>()
      if WorkoutScheduler.isSupported {
        for scheduled in await WorkoutScheduler.shared.scheduledWorkouts where scheduled.complete {
          done.insert(scheduled.plan.id)
        }
      }
      for workout in await workouts(since: since) {
        if let plan = try? await workout.workoutPlan { done.insert(plan.id) }
      }
      return Set(done.compactMap { known[$0.uuidString] })
    }

    private static func workouts(since: Date) async -> [HKWorkout] {
      guard HKHealthStore.isHealthDataAvailable() else { return [] }
      return await withCheckedContinuation { continuation in
        let query = HKSampleQuery(
          sampleType: HKObjectType.workoutType(),
          predicate: HKQuery.predicateForSamples(withStart: since, end: nil),
          limit: HKObjectQueryNoLimit, sortDescriptors: nil
        ) { _, samples, _ in
          continuation.resume(returning: samples as? [HKWorkout] ?? [])
        }
        store.execute(query)
      }
    }

    // MARK: Preview

    @MainActor
    private static func present(_ plan: WorkoutPlan) -> Any? {
      guard previewHost == nil, let top = topController() else {
        return FlutterError(code: "busy", message: "A preview is already showing", details: nil)
      }
      let host = UIHostingController(
        rootView: WorkoutPreviewHost(plan: plan) {
          // From the presenter, so the clear host leaves too and the app takes touches again.
          previewHost?.presentingViewController?.dismiss(animated: false)
          previewHost = nil
        })
      host.view.backgroundColor = .clear
      host.modalPresentationStyle = .overFullScreen
      previewHost = host
      top.present(host, animated: false)
      return nil
    }

    private static func topController() -> UIViewController? {
      let windows = UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .flatMap { $0.windows }
      var top = (windows.first { $0.isKeyWindow } ?? windows.first)?.rootViewController
      while let presented = top?.presentedViewController { top = presented }
      return top
    }
  }

  // A clear view whose only job is to raise WorkoutKit's preview sheet and
  // report when the person closes it.
  @available(iOS 17.0, *)
  private struct WorkoutPreviewHost: View {
    let plan: WorkoutPlan
    let onClose: () -> Void
    @State private var shown = false

    var body: some View {
      Color.clear
        .workoutPreview(plan, isPresented: $shown)
        .onAppear { shown = true }
        .onChange(of: shown) { _, now in
          if !now { onClose() }
        }
    }
  }
#endif

// The session player's cues outside the app (lib/train/player/player_cues.dart)
// and the standing widget's snapshot (lib/train/rewards/standing_widget.dart).
enum PlayerCues {
  // Step alerts keep 7000 to 7099, clear of the Dart notifications' ranges
  // (1 to 3, 1000s, 3000s, 5000s, Train's 6000s); scheduled here, not through
  // flutter_local_notifications, whose taps ignore them and so just open the app.
  static let alertBase = 7000
  static let alertCount = 12
  private static var alertIDs: [String] { (0..<alertCount).map { String(alertBase + $0) } }
  // "Still going?" 30 minutes past a last step's planned end; apart from the
  // step alerts, which are replaced on every trip to the background.
  private static let stillGoingID = "7100"

  static func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "sessionCue":
      guard #available(iOS 17.0, *) else { return result(nil) }
      guard let title = args["title"] as? String, let step = args["step"] as? String else {
        return result(FlutterError(code: "bad-arguments", message: "sessionCue takes title and step", details: nil))
      }
      let state = TrainSessionAttributes.ContentState(
        step: step, detail: args["detail"] as? String, next: args["next"] as? String,
        from: date(args["from"]), ends: date(args["ends"]), left: (args["left"] as? NSNumber)?.intValue,
        over: args["over"] as? String, runsOn: args["runsOn"] as? Bool,
        done: args["done"] as? Bool ?? false)
      Task { @MainActor in
        do {
          try await TrainSessionActivity.show(title: title, state: state)
          result(nil)
        } catch {
          // ActivityKit's refusal: Live Activities off, or too many.
          result(FlutterError(code: "refused", message: "\(error)", details: nil))
        }
      }
    case "sessionEnd":
      cancelAlerts()
      cancelStillGoing()
      guard #available(iOS 17.0, *) else { return result(nil) }
      Task { @MainActor in
        await TrainSessionActivity.end()
        result(nil)
      }
    case "stepAlerts":
      cancelAlerts()
      let alerts = (args["alerts"] as? [[String: Any]] ?? []).prefix(alertCount)
      let now = Date()
      for (i, alert) in alerts.enumerated() {
        guard let at = date(alert["at"]), at > now, let title = alert["title"] as? String else { continue }
        let content = UNMutableNotificationContent()
        content.title = title
        if let body = alert["body"] as? String { content.body = body }
        content.sound = .default
        content.threadIdentifier = "train-player"
        content.interruptionLevel = .active
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: at.timeIntervalSince(now), repeats: false)
        UNUserNotificationCenter.current().add(
          UNNotificationRequest(identifier: alertIDs[i], content: content, trigger: trigger))
      }
      result(nil)
    case "stillGoing":
      cancelStillGoing()
      if let at = date(args["at"]), at > Date(), let title = args["title"] as? String {
        let content = UNMutableNotificationContent()
        content.title = title
        if let body = args["body"] as? String { content.body = body }
        content.sound = .default
        content.threadIdentifier = "train-player"
        content.interruptionLevel = .active
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: at.timeIntervalSinceNow, repeats: false)
        UNUserNotificationCenter.current().add(
          UNNotificationRequest(identifier: stillGoingID, content: content, trigger: trigger))
      }
      result(nil)
    case "standing":
      TrainStanding.save(args["json"] as? String)
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // Also at launch: a killed app leaves none behind for a session not running.
  static func cancelAlerts() {
    let center = UNUserNotificationCenter.current()
    center.removePendingNotificationRequests(withIdentifiers: alertIDs)
    center.removeDeliveredNotifications(withIdentifiers: alertIDs)
  }

  static func cancelStillGoing() {
    let center = UNUserNotificationCenter.current()
    center.removePendingNotificationRequests(withIdentifiers: [stillGoingID])
    center.removeDeliveredNotifications(withIdentifiers: [stillGoingID])
  }

  private static func date(_ value: Any?) -> Date? {
    (value as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue / 1000) }
  }
}
