import Kit
import SwiftUI

/// Settings › Reminders: check-ins (pace, window, bedtime), mood prompts, "Still there?", and "Turn off all
/// reminders" (`settings.turnOffAllReminders()`, undone with `settings.restore`).
struct RemindersScreen: View {
    @Environment(Navigator.self) private var navigator

    var body: some View {
        Page("Settings", back: { navigator.back() }) {
            Text("Reminders").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
        }
    }
}
