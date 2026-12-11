#if os(iOS)
  import ActivityKit
  import Foundation
  import WidgetKit

  // Compiled into the app and the widget extension. The session player's Live
  // Activity (lib/train/player/player_cues.dart through WorkoutChannel.swift,
  // drawn by TrainWidgets.swift) and the standing widget's snapshot.

  @available(iOS 17.0, *)
  struct TrainSessionAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
      var step: String
      // "Round 2 of 4 · Set 1 of 3", "Get ready", "Paused".
      var detail: String?
      // "Then: Squat, set 2 of 3", "Last step".
      var next: String?
      // The countdown: the system's timer text runs from these with no update.
      var from: Date?
      var ends: Date?
      // Seconds left while paused, shown still.
      var left: Int?
      // Shown once the countdown has ended with no update: "Now: Squat, set 2
      // of 3", "Session done".
      var over: String?
      // The session's last step, which runs on past `ends` until the person
      // finishes it: the countdown then counts the time over up. Optional so
      // a state saved by an older build still decodes.
      var runsOn: Bool?
      var done: Bool
    }

    let title: String
  }

  // Updates are local only: no push token is asked for, so a suspended app
  // cannot move the activity past the current step; the step alerts cover that.
  @available(iOS 17.0, *)
  enum TrainSessionActivity {
    static func show(title: String, state: TrainSessionAttributes.ContentState) async throws {
      let content = ActivityContent(state: state, staleDate: state.ends)
      let running = Activity<TrainSessionAttributes>.activities.filter {
        $0.activityState == .active || $0.activityState == .stale
      }
      if let current = running.first(where: { $0.attributes.title == title }) {
        await current.update(content)
        return
      }
      await end()
      guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
      _ = try Activity.request(
        attributes: TrainSessionAttributes(title: title), content: content, pushType: nil)
    }

    static func end() async {
      for activity in Activity<TrainSessionAttributes>.activities {
        await activity.end(nil, dismissalPolicy: .immediate)
      }
    }
  }

  // Written by the app (lib/train/rewards/standing_widget.dart); only derived,
  // non-sensitive figures: the standing level's name and bar, the week streak,
  // the owed count and the next session's title and time.
  struct TrainStanding: Codable {
    static let key = "train.standing"
    static let widgetKind = "TrainStandingWidget"
    static let supportedVersion = 1

    let version: Int
    let level: String
    let progress: Double
    let toNext: String
    let streak: Int
    let owed: Int
    let next: Next?

    struct Next: Codable {
      let title: String
      // Milliseconds since the epoch.
      let at: Double
      let minutes: Int

      var date: Date { Date(timeIntervalSince1970: at / 1000) }
    }

    static func load() -> TrainStanding? {
      guard let json = UserDefaults(suiteName: appGroup)?.string(forKey: key),
        let standing = try? JSONDecoder().decode(TrainStanding.self, from: Data(json.utf8)),
        standing.version == supportedVersion
      else { return nil }
      return standing
    }

    // Nil clears it, as on sign-out.
    static func save(_ json: String?) {
      let defaults = UserDefaults(suiteName: appGroup)
      if let json {
        defaults?.set(json, forKey: key)
      } else {
        defaults?.removeObject(forKey: key)
      }
      WidgetCenter.shared.reloadTimelines(ofKind: widgetKind)
    }
  }
#endif
