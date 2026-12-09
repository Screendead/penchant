import HealthKit

// What the watch app and Runner both need of HealthKit for a Train workout:
// the activity a session runs as, and the mark its saved workout carries.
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

enum TrainWorkoutMark {
  // The metadata key holding the session's id (ScheduledSession.id) on a
  // workout the watch app saved.
  static let sessionKey = "PenchantSession"
  static let watchBundle = "com.screendead.penchant.watchkitapp"

  // The session id, "" for a workout of Penchant's with none, nil for
  // another app's.
  static func session(of workout: HKWorkout) -> String? {
    if let id = workout.metadata?[sessionKey] as? String { return id }
    return workout.sourceRevision.source.bundleIdentifier == watchBundle ? "" : nil
  }
}
