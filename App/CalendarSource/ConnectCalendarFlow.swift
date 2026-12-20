import Kit
import SwiftUI

/// "Connect your calendar": the words the consent uses, then the system's full-access sheet. Shown once per reason,
/// from a Need and from a card on Patterns that waits for busy times.
struct ConnectCalendarFlow: View {
    @Environment(Navigator.self) private var navigator
    @Environment(PatternsModel.self) private var patterns

    var body: some View {
        FlowPage(
            "Connect your calendar", lead: "Reads busy times only, never titles. Adds the meal blocks you choose.",
            leave: FlowAction("Not now") { navigator.endFlow() },
            primary: FlowAction(patterns.calendarAccess == .allowed ? "Connected" : "Connect", enabled: patterns.calendarAccess == .notAsked) {
                Task {
                    await patterns.askForCalendar()
                    navigator.endFlow()
                }
            })
    }
}

enum CalendarRenders {
    @MainActor static var cases: [RenderCase] {
        [RenderCase("connect-calendar") { _ in ConnectCalendarFlow() }]
    }
}
