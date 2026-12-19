import AppIntents
import Foundation
import Wire

/// "Log wine in Penchant", the Log widget's buttons and the Log control. A `LiveActivityIntent`, so the system
/// runs it in the app's process, where the journal key is.
struct LogHabitIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Log a habit"

    @Parameter(title: "Habit") var habit: HabitEntity
    @Parameter(title: "Amount", default: 1) var amount: Double
    /// `ActionRequest.Via`'s name; Siri and Shortcuts leave it empty.
    @Parameter(title: "From") var from: String?

    init() {}

    init(habit: HabitEntity, amount: Double = 1, via: ActionRequest.Via) {
        self.habit = habit
        self.amount = amount
        from = via.rawValue
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let via = from.flatMap(ActionRequest.Via.init) ?? .siri
        let outcome = await IntentBridge.send(.log(habitId: habit.id, quantity: amount, via: via))
        return .result(dialog: IntentDialog(stringLiteral: outcome.words))
    }
}
