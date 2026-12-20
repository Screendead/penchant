import Engine
import Foundation
import Observation
import Store
import Wire

enum SessionStartSource: String, Sendable { case phone, watch, coach, intent }

enum SessionStartRefusal: Error, Equatable, Sendable {
    /// One session at a time.
    case running
}

/// The running session, one per app process. Screens only observe it: dismissing, replacing or popping the player
/// does nothing to the run. Only `end` stops it.
@MainActor @Observable final class SessionHost {
    private(set) var run: SessionRun?
    /// Set while delete account runs: a session ended from the Watch or the Live Activity must not write a log
    /// after its collection was swept.
    @ObservationIgnored var refusesSaves = false
    @ObservationIgnored private weak var journal: JournalModel?
    @ObservationIgnored private var workouts: any WorkoutRunning = PreviewWorkouts()
    @ObservationIgnored private var watch: any WatchWorkoutLinking = PreviewWatchWorkouts()

    /// Called each time a journal opens; a run found in the sealed device file `session-run` with no end resumes.
    func attach(_ journal: JournalModel, workouts: any WorkoutRunning, watch: any WatchWorkoutLinking) {
        self.journal = journal
        refusesSaves = false
        self.workouts = workouts
        self.watch = watch
        SessionRuntime.resume(self, journal: journal)
    }

    func start(_ plan: SessionPlan, ref: SessionRef?, from source: SessionStartSource) throws(SessionStartRefusal) {
        guard run == nil, let journal else { throw .running }
        let started = SessionRun(id: UUID().uuidString, ref: ref, plan: plan, startedAt: journal.clock())
        run = started
        SessionRuntime.started(started, from: source, journal: journal, workouts: workouts, watch: watch)
    }

    func apply(_ op: SessionOp) {
        guard var current = run, let journal else { return }
        current.apply(op, at: journal.clock())
        run = current
        SessionRuntime.changed(current, by: op, journal: journal, watch: watch)
    }

    /// True when the run's log was saved.
    @discardableResult func end(save: Bool) async -> Bool {
        guard let current = run, let journal else { return false }
        let saved = await SessionRuntime.ended(
            current, save: save && !refusesSaves, journal: journal, workouts: workouts, watch: watch)
        run = nil
        return saved
    }

    /// For renders and a resumed run.
    func hold(_ run: SessionRun?) { self.run = run }
}
