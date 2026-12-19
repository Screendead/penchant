import AppIntents
import SwiftUI
import WidgetKit

/// The Log control for Control Centre, the Lock Screen and the Action button. The kind is the old app's.
struct LogControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: "LogControl", intent: LogControlChoice.self) { choice in
            ControlWidgetButton(action: LogControlIntent(habit: choice.habit)) {
                Label(choice.habit?.name ?? "Log", systemImage: "plus")
            }
        }
        .displayName("Log")
    }
}

struct LogControlChoice: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "Habit"

    @Parameter(title: "Habit") var habit: HabitEntity?
}
