import Actions
import Foundation
import Store
import Wire

/// The one door from outside the app into the journal: widgets, controls, Siri and the Watch all ask here, and
/// each request becomes an action run in the app's process with the journal key. One per process, attached at
/// launch, because an intent may start the process with no window.
@MainActor final class SurfaceHost {
    static let shared = SurfaceHost()

    var app: AppModel?
    let files: SurfaceFiles
    /// The log a surface made last, for the widget's Undo and "What was going on?".
    private(set) var lastLog: LastLog?
    /// Request ids from the Watch already run, newest last, echoed to it in the context's `received`.
    private(set) var receivedFromWatch: [String] {
        didSet { defaults.set(receivedFromWatch, forKey: Self.receivedKey) }
    }
    private let defaults: UserDefaults
    /// Kept on disk: a Watch that never hears its log was counted goes on adding it to the phone's total.
    private static let receivedKey = "watch.received"
    /// More than a wrist logs between two contexts.
    private static let receivedLimit = 200
    private var tokens: [String: UndoToken] = [:]
    private var listeners: [Task<Void, Never>] = []

    init(files: SurfaceFiles = .appGroup, defaults: UserDefaults = .standard) {
        self.files = files
        self.defaults = defaults
        receivedFromWatch = defaults.stringArray(forKey: Self.receivedKey) ?? []
    }

    /// Sign-out: nothing of the last person stays.
    func forget() {
        files.clear()
        receivedFromWatch = []
        lastLog = nil
        tokens = [:]
    }

    func attach(_ app: AppModel) {
        self.app = app
        IntentBridge.perform = { [weak self] request, confirmed in
            await self?.perform(request, confirmed: confirmed)
                ?? SurfaceOutcome(result: .refused, words: "Open Penchant to save it.", request: request)
        }
        IntentBridge.answerCheckIn = { [weak self] promptID, answer, at in
            await self?.answerCheckIn(promptID: promptID, answer: answer, at: at)
                ?? SurfaceOutcome(result: .refused, words: "Open Penchant to answer.", request: nil)
        }
        IntentBridge.session = { [weak app] control in await app?.sessionHost.control(control) }
        app.start()
        let watch = app.services.watch
        listeners = [
            Task { [weak self] in
                for await request in watch.requests() {
                    _ = await self?.perform(request)
                    watch.finished(request)
                }
            },
            Task { [weak self] in
                for await delivery in watch.checkInAnswers() {
                    let answer = delivery.answer
                    let outcome = await self?.answerCheckIn(
                        promptID: answer.id, answer: answer.answer, at: Date(timeIntervalSince1970: answer.at), uid: answer.uid)
                    delivery.reply(outcome?.result == .done)
                }
            },
        ]
    }

    /// The open journal, waiting up to `patience` for sign-in and the key after a cold start.
    func journal(within patience: Duration = .seconds(10)) async -> JournalModel? {
        let deadline = ContinuousClock.now + patience
        while true {
            if let app, let journal = app.journal, app.phase == .ready || app.phase == .firstRun { return journal }
            if app?.phase == .signedOut || ContinuousClock.now >= deadline { return nil }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    /// Runs a log or its undo. With no journal open a request waits in the handoff file, which holds ids, an
    /// amount and a time only.
    func perform(_ request: ActionRequest, confirmed: Bool = false) async -> SurfaceOutcome {
        guard request.isValid else { return SurfaceOutcome(result: .refused, words: "That wasn't saved.", request: request) }
        guard let journal = await journal() else {
            if app?.phase == .signedOut {
                return SurfaceOutcome(result: .refused, words: "Sign in to Penchant first.", request: request)
            }
            files.appendHandoff(request)
            return SurfaceOutcome(result: .waiting, words: "Open Penchant to save it.", request: request)
        }
        let via: LoggedVia = request.via == .watch ? .watch : .widget
        let outcome: SurfaceOutcome
        switch request.kind {
        case .log:
            // A second create on the same id would be an update, which the rules may refuse.
            if journal.entry(request.requestId) != nil {
                acknowledge(request)
                app?.surfaces?.write()
                return SurfaceOutcome(result: .done, words: "Already logged.", request: request)
            }
            let at = min(Date(timeIntervalSince1970: request.madeAt), Date())
            let receipt = await journal.run(
                EntryLog.self, .init(habitId: request.habitId, quantity: request.quantity, at: at), via: via,
                confirmed: confirmed, id: request.requestId)
            outcome = Self.outcome(receipt, request)
            if outcome.result == .done {
                tokens[request.requestId] = receipt?.undo
                lastLog = LastLog(requestId: request.requestId, habitId: request.habitId, at: Date().timeIntervalSince1970)
            }
        case .undo:
            let receipt: ActionReceipt?
            if let token = tokens.removeValue(forKey: request.requestId) {
                receipt = await journal.undo(token, via: via)
            } else {
                receipt = await journal.run(EntryDelete.self, .init(entryId: request.requestId), via: via, confirmed: true)
            }
            outcome = Self.outcome(receipt, request)
            if lastLog?.requestId == request.requestId { lastLog = nil }
        }
        acknowledge(request)
        app?.surfaces?.write()
        await journal.habitHealth?.caughtUp(request.kind == .log && outcome.result == .done ? request.requestId : nil)
        return outcome
    }

    private func acknowledge(_ request: ActionRequest) {
        guard request.via == .watch, !receivedFromWatch.contains(request.requestId) else { return }
        receivedFromWatch = Array((receivedFromWatch + [request.requestId]).suffix(Self.receivedLimit))
    }

    /// Requests made while no journal was open, oldest first. Called once the journal is ready.
    func drainHandoff() async {
        for request in files.drainHandoff() { _ = await perform(request) }
    }

    /// A check-in answered from the Next widget or the Watch. Sealed here or not written: never queued. `uid`: the
    /// account the surface showed.
    func answerCheckIn(promptID: String, answer: Int32, at: Date, uid: String? = nil) async -> SurfaceOutcome {
        guard let app, let journal = await journal(), uid == nil || uid == journal.uid else {
            return SurfaceOutcome(result: .refused, words: "Open Penchant to answer.", request: nil)
        }
        let outcome = await CheckInAnswers.answer(promptID: promptID, answer: answer, at: at, journal: journal, app: app)
        app.surfaces?.write()
        return outcome
    }

    private static func outcome(_ receipt: ActionReceipt?, _ request: ActionRequest) -> SurfaceOutcome {
        guard let receipt else { return SurfaceOutcome(result: .refused, words: "That wasn't saved.", request: request) }
        let result: SurfaceOutcome.Result =
            switch receipt.outcome {
            case .applied: .done
            case .refused: .refused
            case .needsConfirm: .needsConfirm
            }
        return SurfaceOutcome(result: result, words: receipt.words, request: request)
    }
}
