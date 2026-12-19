import AppIntents
import Foundation
import Kit
import SwiftUI
import Wire

/// "Log wine in Penchant", the Log widget's buttons and the Log control. A `LiveActivityIntent`, so the system
/// runs it in the app's process, where the journal key is.
struct LogHabitIntent: LiveActivityIntent, UndoableIntent {
    static let title: LocalizedStringResource = "Log a habit"
    static let supportedModes: IntentModes = .background

    @Parameter(title: "Habit") var habit: HabitEntity
    @Parameter(title: "Amount", default: 1, inclusiveRange: (0.25, 1000)) var amount: Double

    /// Not a parameter, so Shortcuts never shows it; the system rebuilds a widget's intent from its parameters
    /// alone, so this is `.siri` in every `perform`. The app records Siri and widget logs alike.
    private var via: ActionRequest.Via = .siri

    static var parameterSummary: some ParameterSummary { Summary("Log \(\.$amount) \(\.$habit)") }

    init() {}

    init(habit: HabitEntity, amount: Double = 1, via: ActionRequest.Via) {
        self.habit = habit
        self.amount = amount
        self.via = via
    }

    func perform() async throws -> some IntentResult & ShowsSnippetIntent {
        var outcome = await IntentBridge.send(.log(habitId: habit.id, quantity: amount, via: via))
        if outcome.result == .needsConfirm, let request = outcome.request {
            try await requestConfirmation(
                actionName: .log, snippetIntent: LogSnippetIntent(outcome, theme: LogSnippetIntent.theme()))
            outcome = await IntentBridge.send(request, confirmed: true)
        }
        if outcome.result == .done, let request = outcome.request {
            let words = outcome.words
            await MainActor.run {
                undoManager?.registerUndo(withTarget: UndoLogIntent.Target.shared) { _ in
                    Task { @MainActor in _ = await UndoLogIntent.undo(request.requestId, habitID: request.habitId) }
                }
                undoManager?.setActionName(words)
            }
        }
        return .result(snippetIntent: LogSnippetIntent(outcome, theme: LogSnippetIntent.theme()))
    }
}

/// The card under a log: the receipt's words and Undo. Its Undo runs `UndoLogIntent`, after which the system
/// performs this again, so it reads what became of the log rather than trusting its parameters.
struct LogSnippetIntent: SnippetIntent {
    static let title: LocalizedStringResource = "Logged"
    static let isDiscoverable = false

    @Parameter(title: "Log") var requestID: String?
    @Parameter(title: "Habit") var habitID: String?
    @Parameter(title: "Words") var words: String
    @Parameter(title: "Done") var done: Bool
    @Parameter(title: "Theme") var theme: String

    init() {}

    init(_ outcome: SurfaceOutcome, theme: String) {
        requestID = outcome.request?.requestId
        habitID = outcome.request?.habitId
        words = outcome.words
        done = outcome.result == .done
        self.theme = theme
    }

    static func theme() -> String { SurfaceFiles.appGroup.state()?.theme ?? "paper" }

    func perform() async throws -> some IntentResult & ShowsSnippetView {
        let outcome = await MainActor.run { () -> SurfaceOutcome in
            if let requestID, let undoneWords = UndoLogIntent.undone[requestID] {
                return SurfaceOutcome(result: .done, words: undoneWords, request: nil)
            }
            let request = requestID.flatMap { id in
                habitID.map { ActionRequest(kind: .log, requestId: id, habitId: $0, madeAt: 0, via: .siri) }
            }
            return SurfaceOutcome(result: done ? .done : .needsConfirm, words: words, request: done ? request : nil)
        }
        return .result(view: LogSnippet(outcome: outcome, theme: Theme.named(theme)))
    }
}
