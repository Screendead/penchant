import Kit
import SwiftUI
import Wire

/// The Watch app's one page: the check-in while it is due, then today's habits. In the phone's theme, still.
struct WatchRoot: View {
    @Environment(WatchModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.xs) {
                if let due = model.checkIn { WatchCheckInRow(checkIn: due) }
                WatchHabitList()
            }
        }
        .dressed(Theme.named(model.extras.theme))
    }
}
