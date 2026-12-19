import AppIntents
import Foundation
import Wire

/// The Log control's setting: the habit chosen when it was added. The name and parameter are the old app's, so a
/// control already placed keeps its habit.
struct LogControlIntent: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "Habit"

    @Parameter(title: "Habit") var habit: HabitEntity?

    init() {}

    init(habit: HabitEntity?) { self.habit = habit }
}

/// The Log control's tap: one of the chosen habit, or of the top habit when none was chosen.
struct LogOneIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Log one"
    static let isDiscoverable = false

    @Parameter(title: "Habit") var habit: HabitEntity?

    init() {}

    init(habit: HabitEntity?) { self.habit = habit }

    func perform() async throws -> some IntentResult {
        guard let habit = habit ?? HabitEntity.all().first else { return .result() }
        _ = await IntentBridge.send(.log(habitId: habit.id, via: .control))
        return .result()
    }
}
