import Engine
import Kit
import Store
import SwiftUI

/// The Training place: today's session or the next one, Start, then rows.
struct TrainingScreen: View {

    var body: some View { Stub(name: "Training") }
}

struct PlanScreen: View {

    var body: some View { Stub(name: "This week") }
}

struct TodaysSessionPage: View {
    let need: Need
    let done: () -> Void

    var body: some View { Stub(name: need.title, close: done) }
}

/// A week of the plan in the conversation.
struct PlanPreviewCard: View {
    let weekStart: DayKey

    var body: some View { EmptyView() }
}
