import AppIntents
import SwiftUI
import WidgetKit

/// The Log control for Control Centre, the Lock Screen and the Action button. The kind is the old app's.
struct LogControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: "LogControl", provider: LogControlProvider()) { habit in
            ControlWidgetButton(action: LogOneIntent(habit: habit)) {
                Label(habit.map { "Log \($0.name)" } ?? "Choose a habit", systemImage: "plus.circle")
            }
        }
        .displayName("Log one")
        .description("Logs one of a habit.")
        .promptsForUserConfiguration()
    }
}

/// The chosen habit read again from the snapshot, so a renamed habit shows its new name.
struct LogControlProvider: AppIntentControlValueProvider {
    func previewValue(configuration: LogControlIntent) -> HabitEntity? { configuration.habit }

    func currentValue(configuration: LogControlIntent) async throws -> HabitEntity? {
        guard let id = configuration.habit?.id else { return nil }
        return HabitEntity.all().first { $0.id == id } ?? configuration.habit
    }
}
