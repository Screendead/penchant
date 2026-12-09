import SwiftUI

// The watch app's root: the habits and Train side by side, and a workout or
// its summary over both while there is one.
struct WatchRoot: View {
  @ObservedObject var journal: WatchJournal
  @ObservedObject var train: TrainWorkout

  private enum Page: Hashable {
    case habits, train
  }

  @State private var page = Page.habits

  var body: some View {
    Group {
      if let face = train.face {
        WorkoutScreen(
          face: face,
          actions: TrainActions(
            pause: train.pause, resume: train.resume, done: train.done, next: train.next, end: train.end,
            carryOn: train.carryOn))
      } else if let summary = train.summary {
        SummaryScreen(summary: summary, done: train.dismissSummary)
      } else {
        TabView(selection: $page) {
          HabitList(journal: journal)
            .tag(Page.habits)
          TrainList(
            sessions: train.sessions, heard: train.heard, healthRefused: train.problem == .health,
            failed: train.problem == .failed, start: train.start
          )
          .tag(Page.train)
        }
        .tabViewStyle(.page)
      }
    }
    // A complication opens the app on a habit, whichever page was showing.
    .onChange(of: journal.focus) { _, habit in
      if habit != nil { page = .habits }
    }
    #if DEBUG
      .onAppear {
        if WatchDemoTrain.requested { page = .train }
      }
    #endif
  }
}

#if DEBUG
  enum WatchDemoTrain {
    static var name: String? {
      let arguments = ProcessInfo.processInfo.arguments
      guard let flag = arguments.firstIndex(of: "-penchantDemo"), arguments.indices.contains(flag + 1),
        arguments[flag + 1].hasPrefix("train-")
      else { return nil }
      return arguments[flag + 1]
    }

    static var requested: Bool { name != nil }
  }
#endif
