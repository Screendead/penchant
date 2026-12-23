import Kit
import SwiftUI
import Wire

/// The Watch app: the check-in while it is due and today's habits, Train beside them, and a workout or its summary
/// over both while there is one. In the phone's theme, still.
struct WatchRoot: View {
    @Environment(WatchModel.self) private var model
    @Environment(WatchTrainModel.self) private var train
    @State private var page: Page

    enum Page: Hashable { case habits, train }

    init(page: Page = .habits) { _page = State(initialValue: page) }

    var body: some View {
        Group {
            if let face = train.face {
                WatchWorkoutScreen(face: face)
            } else if let summary = train.summary {
                WatchTrainSummary(summary: summary)
            } else {
                TabView(selection: $page) {
                    // Clear of the page dots, which sit over the right edge.
                    ScrollView { habits.padding(.trailing, Space.xs) }.tag(Page.habits)
                    ScrollView { WatchTrainList().padding(.trailing, Space.xs) }.tag(Page.train)
                }
                #if os(watchOS)
                    .tabViewStyle(.verticalPage)
                #else
                    .tabViewStyle(.page(indexDisplayMode: .never))
                #endif
            }
        }
        // A complication opens the app on a habit, whichever page was showing.
        .onChange(of: model.focus) { _, habit in
            if habit != nil { page = .habits }
        }
        .dressed(Theme.named(model.extras.theme))
    }

    private var habits: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            if let due = model.checkIn { WatchCheckInRow(checkIn: due) }
            WatchHabitList()
        }
    }
}
