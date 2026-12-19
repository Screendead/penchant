import AppIntents
import SwiftUI
import WidgetKit
import Wire

/// One tap logs one of the chosen habit, from Control Centre, the Smart Stack or the Action button.
struct WatchLogControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: "WatchLogControl", provider: Provider()) { habit in
            ControlWidgetButton(action: habit.map(WatchLogIntent.init(habit:)) ?? WatchLogIntent()) {
                Label(habit?.name ?? "Log", systemImage: "plus")
            }
        }
        .displayName("Log")
        .description("Logs one of a habit.")
    }

    struct Provider: AppIntentControlValueProvider {
        func previewValue(configuration: WatchLogControlConfiguration) -> WatchHabitEntity? {
            configuration.habit ?? WatchHabitEntity.all().first
        }

        func currentValue(configuration: WatchLogControlConfiguration) async throws -> WatchHabitEntity? {
            let habits = WatchHabitEntity.all()
            return habits.first { $0.id == configuration.habit?.id } ?? configuration.habit ?? habits.first
        }
    }
}

struct WatchLogControlConfiguration: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "Log"

    @Parameter(title: "Habit") var habit: WatchHabitEntity?

    init() {}
}
