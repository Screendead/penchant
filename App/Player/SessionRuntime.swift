import Engine
import Foundation
import Store
import Wire

/// What a run's changes do outside the engine: the sealed device file `session-run` written before a tap returns,
/// the Watch's cue, the iPhone workout with no Watch, and the log saved at the end. `SessionHost` calls these and
/// nothing else does.
@MainActor enum SessionRuntime {
    static func resume(_ host: SessionHost, journal: JournalModel) {}

    static func started(
        _ run: SessionRun, from source: SessionStartSource, journal: JournalModel, workouts: any WorkoutRunning,
        watch: any WatchWorkoutLinking
    ) {}

    static func changed(_ run: SessionRun, by op: SessionOp, journal: JournalModel, watch: any WatchWorkoutLinking) {}

    static func ended(
        _ run: SessionRun, save: Bool, journal: JournalModel, workouts: any WorkoutRunning,
        watch: any WatchWorkoutLinking
    ) async {}
}
