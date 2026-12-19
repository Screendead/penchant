import Kit
import SwiftUI

/// The shared pieces drawn on their own: the shell after a +1, the day line, and a flow page with every part.
enum SpineRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("spine-undo-bar", prepare: { journal in
                if let coffee = journal.activeHabits.first { await journal.logOne(coffee) }
            }) { _ in RootView() },
            // The day line Today reads, alone, at the preview clock.
            RenderCase("spine-day-line") { journal in
                FlowPage("Day line", content: { Text(journal.dayLine).type(TypeScale.body) })
            },
            RenderCase("spine-flow-page") { journal in
                FlowPage(
                    "How much wine?", page: 1, of: 3, back: {}, leave: FlowAction("Close") {},
                    primary: FlowAction("Log 2 glasses") {}, secondary: FlowAction("Change the time") {}
                ) {
                    VStack(spacing: ChoiceRow.gap) {
                        AmountStepper(value: .constant(2), unit: "glasses")
                        ChoiceRow("Coffee", habitSlot: 0) {}
                        ChoiceRow("Habits", selected: true) {}
                        KitField("Email", text: .constant(""))
                    }
                }
            },
        ]
    }
}
