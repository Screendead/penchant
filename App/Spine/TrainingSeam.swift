import Foundation
import SwiftUI
import Wire

// The system services the switch build adds, each behind a protocol with a fake for previews and renders. The
// live types are their owners': HealthKit workouts in `App/Workouts`, the Watch's workout channel in
// `App/WatchLink`, DeviceActivity in `App/ScreenTime`. Nothing else imports those frameworks.

// MARK: HealthKit workouts

enum WorkoutEvent: Equatable, Sendable {
    case heart(bpm: Int)
    case paused, resumed
    /// The system ended the workout, or it could not start: the reason in words.
    case ended(reason: String?)
}

/// An `HKWorkoutSession` on this iPhone, for a session started with no Watch. A workout the Watch owns arrives
/// through `WatchWorkoutLinking` instead.
protocol WorkoutRunning: Sendable {
    /// Whether `connect` will put iOS's own question on the screen.
    func willAsk() async -> Bool
    /// Asks for the workout types once. True once the sheet was answered.
    func connect() async -> Bool
    /// Starts a workout for the session `id`; events follow until it ends.
    func start(id: String, kind: String, activity: String, at: Date) async -> AsyncStream<WorkoutEvent>
    func pause() async
    func resume() async
    /// Ends and saves the workout to Health, or discards it.
    func end(save: Bool) async
    /// A workout HealthKit recovered after a crash, by session id.
    func recovered() async -> String?
}

actor PreviewWorkouts: WorkoutRunning {
    func willAsk() -> Bool { false }
    func connect() -> Bool { true }
    func start(id: String, kind: String, activity: String, at: Date) -> AsyncStream<WorkoutEvent> { AsyncStream { $0.finish() } }
    func pause() {}
    func resume() {}
    func end(save: Bool) {}
    func recovered() -> String? { nil }
}

// MARK: The Watch's workout channel

/// `LiveMessage`s to and from the Watch while a session runs: begin, cues, pause, resume, next, end one way; wrist
/// commands and heart rate the other. The wire is `Packages/Wire/TrainWire.swift`, unchanged from the frozen Watch.
protocol WatchWorkoutLinking: Sendable {
    /// Today's sessions for the wrist to start, replacing the last ones sent.
    func push(_ today: TrainToday) async
    /// Opens the Watch app for a workout; which session it is for goes with `send` once it speaks. False when it did not
    /// open in time.
    func open(_ begin: LiveMessage) async -> Bool
    func send(_ message: LiveMessage) async
    func messages() -> AsyncStream<LiveMessage>
}

actor PreviewWatchWorkouts: WatchWorkoutLinking {
    private(set) var sent: [LiveMessage] = []
    func push(_ today: TrainToday) {}
    func open(_ begin: LiveMessage) -> Bool {
        sent.append(begin)
        return true
    }
    func send(_ message: LiveMessage) { sent.append(message) }
    nonisolated func messages() -> AsyncStream<LiveMessage> { AsyncStream { $0.finish() } }
}

// MARK: Screen Time

enum ScreenTimeAccess: Equatable, Sendable { case unavailable, notAsked, allowed, denied }

/// Family Controls and DeviceActivity. The extension in `ScreenTime/` appends each step passed to the App Group;
/// `crossings` reads them and `sealed` removes the ones the journal now holds.
protocol ScreenTimeWatching: Sendable {
    func access() async -> ScreenTimeAccess
    /// Shows the system's Family Controls sheet.
    func ask() async -> ScreenTimeAccess
    /// Whether the person has picked any app or category. The picker itself is a SwiftUI view of the owner's.
    func hasSelection() async -> Bool
    /// Schedules the daily ladder over the current selection; called after the picker closes and at each launch.
    func watch() async
    func stop() async
    func crossings() async -> [ScreenCrossing]
    func sealed(_ count: Int) async
}

actor PreviewScreenTime: ScreenTimeWatching {
    private var state: ScreenTimeAccess
    private var waiting: [ScreenCrossing]

    init(access: ScreenTimeAccess = .notAsked, crossings: [ScreenCrossing] = []) {
        state = access
        waiting = crossings
    }

    func access() -> ScreenTimeAccess { state }
    func ask() -> ScreenTimeAccess {
        state = .allowed
        return state
    }
    func hasSelection() -> Bool { state == .allowed }
    func watch() {}
    func stop() {}
    func crossings() -> [ScreenCrossing] { waiting }
    func sealed(_ count: Int) { waiting.removeFirst(min(count, waiting.count)) }
}

extension EnvironmentValues {
    @Entry var workouts: any WorkoutRunning = PreviewWorkouts()
    @Entry var watchWorkouts: any WatchWorkoutLinking = PreviewWatchWorkouts()
    @Entry var screenTime: any ScreenTimeWatching = PreviewScreenTime()
}
