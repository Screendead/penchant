import Kit
import Store
import SwiftUI

/// Delete account: Export first is offered, then the person proves it is them (their password, or Sign in with
/// Apple again for an account with Apple), then confirms. Confirming calls `AppModel.beginErase`, and the erase
/// itself is `ErasingScreen`.
struct DeleteAccountFlow: View {
    @Environment(Navigator.self) private var navigator
    @State private var exporting = false

    var body: some View {
        if exporting {
            ExportMaker(leave: { exporting = false }, done: { _ in exporting = false })
        } else {
            FlowPage(
                "Delete your account?", leave: FlowAction("Close") { navigator.endFlow() },
                primary: FlowAction("Export first") { exporting = true },
                secondary: FlowAction("Delete without exporting", enabled: false, ink: .danger) {})
        }
    }
}

/// The window while delete account runs, and on any launch that finds one unfinished. Stopped before anything was
/// removed, it goes back to the journal; stopped later, it offers Try again, and asks for proof again when the
/// server wants it.
struct ErasingScreen: View {
    @Environment(AppModel.self) private var app
    @State private var event: EraseEvent?

    init(event: EraseEvent? = nil) { _event = State(initialValue: event) }

    var body: some View {
        FlowPage(title, centered: true, primary: retry) {
            if let line { Text(line).type(TypeScale.body, .muted) }
        }
        .task { await run() }
    }

    private var title: String {
        switch event {
        case .stopped(_, removing: true): "Not finished"
        default: "Deleting your account"
        }
    }

    private var line: String? {
        switch event {
        case .progress(let progress): EraseWords.line(progress)
        case .stopped(let failure, removing: true): EraseWords.stopped(failure)
        default: nil
        }
    }

    private var retry: FlowAction? {
        guard case .stopped(_, removing: true) = event else { return nil }
        return FlowAction("Try again") { Task { await run() } }
    }

    private func run() async {
        for await next in app.runErase() {
            event = next
            switch next {
            case .stopped(_, removing: false): app.abandonErase()
            case .finished: app.eraseFinished()
            default: break
            }
        }
    }
}

enum EraseWords {
    static func line(_ progress: EraseProgress) -> String {
        switch progress.step {
        case .leaveHouseholds: "Leaving your household"
        case .collections: "Deleting your journal (\(progress.collectionsDone) of \(EraseTable.ownedCollections.count))"
        case .key: "Deleting your journal key"
        case .allowance, .account: "Deleting your account"
        case .device: "Clearing this iPhone"
        }
    }

    static func stopped(_ failure: EraseFailure) -> String {
        switch failure {
        case .offline: "You're offline. Nothing more is deleted until you try again."
        case .unsynced(let count): count == 1 ? "1 change hasn't been sent yet." : "\(count) changes haven't been sent yet."
        case .needsProof: "Sign in again to finish."
        case .failed: "Something went wrong. Try again."
        }
    }
}
