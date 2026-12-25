import Kit
import Store
import SwiftUI

/// Delete account: Export first is offered, then the person proves it is them (their password, or Sign in with
/// Apple again for an account with Apple), then confirms on a page naming what goes. Confirming calls
/// `AppModel.beginErase`, and the erase itself is `ErasingScreen`.
struct DeleteAccountFlow: View {
    enum Page { case start, export, prove, confirm }

    @Environment(Navigator.self) private var navigator
    @Environment(AppModel.self) private var app
    @State private var page: Page
    @State private var details: AccountDetails?
    /// Apple's one-use code from the proof, held in memory until Confirm hands it to `beginErase`.
    @State private var appleCode: String?

    init(page: Page = .start, details: AccountDetails? = nil) {
        _page = State(initialValue: page)
        _details = State(initialValue: details)
    }

    var body: some View {
        FlowSteps(page) { shown in
            switch shown {
            case .start:
                FlowPage(
                    "Delete your account?", leave: FlowAction("Close") { navigator.endFlow() },
                    primary: FlowAction("Export first") { page = .export },
                    secondary: FlowAction("Delete without exporting", enabled: details != nil, ink: .danger) { page = .prove })
            case .export:
                ExportMaker(leave: { page = .start }, done: { saved in page = saved == nil ? .start : .prove })
            case .prove:
                if let details {
                    ProveIdentityPage(details: details) { proof in proved(proof) }
                }
            case .confirm:
                FlowPage(
                    "Delete it all?", back: { page = .start }, leave: FlowAction("Close") { navigator.endFlow() },
                    primary: FlowAction("Delete my account") { app.beginErase(appleCode: appleCode) }
                ) {
                    VStack(alignment: .leading, spacing: Space.xl) {
                        EraseList(title: "Goes", lines: EraseWords.whatGoes(inHousehold: inHousehold))
                        EraseList(title: "Stays", lines: EraseWords.whatStays(habitsInHealth: app.journal?.writesHabitsToHealth ?? false))
                    }
                }
            }
        }
        .task {
            if details == nil { details = await app.account?.details() }
        }
    }

    private var inHousehold: Bool {
        guard let standing = app.journal?.household?.standing else { return false }
        return standing != .none
    }

    private func proved(_ proof: IdentityProof?) {
        guard let proof else {
            page = .start
            return
        }
        if case .apple(_, _, let code) = proof { appleCode = code } else { appleCode = nil }
        page = .confirm
    }
}

private struct EraseList: View {
    let title: String
    let lines: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text(title).type(TypeScale.label, .muted).accessibilityAddTraits(.isHeader)
            ForEach(lines, id: \.self) { line in
                Text(line).type(TypeScale.bodyL).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// The window while delete account runs, and on any launch that finds one unfinished. Stopped before anything was
/// removed, it says why and goes back to the journal; stopped later, it offers Try again, and asks for proof again
/// when the server wants it.
struct ErasingScreen: View {
    @Environment(AppModel.self) private var app
    @State private var event: EraseEvent?
    @State private var running = false
    @State private var proving: AccountDetails?
    private let starts: Bool

    /// An `event` holds the screen there without running, for renders.
    init(event: EraseEvent? = nil, proving: AccountDetails? = nil) {
        _event = State(initialValue: event)
        _proving = State(initialValue: proving)
        starts = event == nil
    }

    var body: some View {
        Group {
            if let proving {
                ProveIdentityPage(details: proving) { proof in proved(proof) }
            } else {
                FlowPage(title, centered: true, primary: primary) {
                    if let line { Text(line).type(TypeScale.bodyL, .muted).multilineTextAlignment(.center) }
                }
            }
        }
        .task { if starts { await run() } }
    }

    private var title: String {
        switch event {
        case .stopped(_, removing: false): "Nothing was deleted"
        case .stopped(_, removing: true): "Not finished"
        case .finished: "Your account is deleted"
        default: "Deleting your account"
        }
    }

    private var line: String? {
        switch event {
        case .progress(let progress): EraseWords.line(progress)
        case .stopped(_, removing: true) where app.eraseNeedsSignIn: EraseWords.stopped(.needsProof)
        case .stopped(let failure, let removing): removing ? EraseWords.stopped(failure) : EraseWords.notStarted(failure)
        default: nil
        }
    }

    private var primary: FlowAction? {
        switch event {
        case .stopped(_, removing: false):
            // No Try again here: starting over proves identity again, so an Apple code is never spent twice.
            FlowAction("Back to your journal") { app.abandonErase() }
        case .stopped(_, removing: true) where app.eraseNeedsSignIn:
            FlowAction("Sign in again") { app.signInToFinishErase() }
        case .stopped(.needsProof, removing: true):
            FlowAction("Sign in again") {
                Task {
                    proving = await app.account?.details()
                    // Asking told Firebase the session was ended elsewhere, and it signed out.
                    if proving == nil { app.signInToFinishErase() }
                }
            }
        case .finished:
            FlowAction("Done") { app.eraseFinished() }
        case .stopped(_, removing: true):
            FlowAction("Try again", enabled: !running) { Task { await run() } }
        default:
            nil
        }
    }

    private func proved(_ proof: IdentityProof?) {
        proving = nil
        guard let proof else { return }
        if case .apple(_, _, let code) = proof { app.proveForErase(appleCode: code) } else { app.proveForErase(appleCode: nil) }
        Task { await run() }
    }

    private func run() async {
        guard !running else { return }
        running = true
        defer { running = false }
        for await next in app.runErase() {
            event = next
            switch next {
            case .progress: app.eraseUnderWay()
            case .finished, .stopped: break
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
        case .account: "Deleting your account"
        case .device: "Clearing this iPhone"
        }
    }

    /// Stopped after something was removed.
    static func stopped(_ failure: EraseFailure) -> String {
        switch failure {
        case .offline: "You're offline. Nothing more is deleted until you try again."
        case .unsynced(let count): count == 1 ? "1 change hasn't been sent yet." : "\(count) changes haven't been sent yet."
        case .needsProof: "Sign in again to finish."
        case .failed: "Something went wrong. Try again."
        }
    }

    /// Stopped before anything was removed.
    static func notStarted(_ failure: EraseFailure) -> String {
        switch failure {
        case .offline: "You're offline."
        case .unsynced(let count): count == 1 ? "1 change hasn't been sent yet." : "\(count) changes haven't been sent yet."
        case .needsProof: "Sign in again first."
        case .failed: "Something went wrong."
        }
    }

    /// The sign-in page's line after an account went from under this phone, or while one waits to be finished.
    static func onSignIn(owed: Bool, elsewhere: Bool) -> String? {
        if owed { return "Sign in again to finish deleting your account." }
        return elsewhere ? "That account was deleted." : nil
    }

    /// The confirm page's first list, in the order it goes.
    static func whatGoes(inHousehold: Bool) -> [String] {
        (inHousehold ? ["Your place in your household"] : [])
            + [
                "Every entry, note and habit", "Your training, food and mood", "Your coach's messages and photos",
                "Your journal key", "Your account", "Penchant's copy on this iPhone",
            ]
    }

    /// The confirm page's other list: what is the person's own and out of Penchant's hands. Everything Penchant writes to
    /// Apple Health belongs in its line.
    static func whatStays(habitsInHealth: Bool) -> [String] {
        ["Files you exported", habitsInHealth ? "Workouts, drinks and caffeine in Apple Health" : "Workouts in Apple Health"]
    }
}
