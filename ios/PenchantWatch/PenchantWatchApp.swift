import SwiftUI
import WatchKit

@main
struct PenchantWatchApp: App {
  // HealthKit hands the app a workout through its delegate (TrainWorkout.swift).
  @WKApplicationDelegateAdaptor(WatchAppDelegate.self) private var delegate
  @StateObject private var journal = WatchJournal()
  @ObservedObject private var train = TrainWorkout.shared
  @Environment(\.scenePhase) private var phase

  var body: some Scene {
    WindowGroup {
      WatchRoot(journal: journal, train: train)
        .onAppear {
          journal.start()
          train.reload()
        }
        .onOpenURL { url in journal.focus = WatchHabitLink.habitID(url) }
        .onChange(of: phase) { _, phase in
          if phase == .active {
            journal.refresh()
            train.reload()
          }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
          Task { @MainActor in
            journal.refresh()
            train.reload()
          }
        }
    }
    // A context from the iPhone wakes the app: the session's delegate takes
    // it and reloads the complications.
    .backgroundTask(.watchConnectivity) {
      await journal.start()
      await journal.settle()
    }
  }
}
