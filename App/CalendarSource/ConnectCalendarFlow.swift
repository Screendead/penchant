import Kit
import SwiftUI
#if canImport(UIKit)
    import UIKit
#endif

/// "Connect your calendar": the words the consent uses, then the system's full-access sheet. Shown once per reason,
/// from a Need and from a card on Patterns that waits for busy times. Refused once, iOS never asks again, so the
/// primary then opens Penchant's page in iPhone Settings.
struct ConnectCalendarFlow: View {
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(PatternsModel.self) private var patterns

    var body: some View {
        FlowPage(
            "Connect your calendar", lead: "Reads busy times only, never titles. Adds the meal blocks you choose.",
            leave: FlowAction(patterns.calendarAccess == .allowed ? "Done" : "Not now") { navigator.endFlow() },
            primary: primary)
    }

    private var primary: FlowAction {
        switch patterns.calendarAccess {
        case .allowed: FlowAction("Connected", enabled: false) {}
        case .notAsked:
            FlowAction("Connect") {
                Task {
                    await patterns.askForCalendar(journal)
                    navigator.endFlow()
                }
            }
        case .denied:
            FlowAction("Open iPhone Settings") {
                #if canImport(UIKit)
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                #endif
            }
        }
    }
}

enum CalendarRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("connect-calendar") { _ in ConnectCalendarFlow() },
            RenderCase("connect-calendar-refused") { _ in
                ConnectCalendarFlow().environment(PatternsModel(calendar: PreviewCalendar(state: .denied)))
            },
        ]
    }
}
