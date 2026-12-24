import Foundation
import WatchConnectivity
import WidgetKit
import Wire

/// The Watch's end of WatchConnectivity: takes the phone's application context into the model and `WatchFiles`,
/// and sends logs, undos and check-in answers.
final class WatchSession: NSObject, WatchSending, @unchecked Sendable {
    static let shared = WatchSession()

    private let lock = NSLock()
    /// Messages made before activation: `transferUserInfo` is an error until then. On disk, since the system keeps only
    /// what it was given.
    private var waiting: [WatchMessage] = WatchFiles.unsent { didSet { WatchFiles.unsent = waiting } }
    private var transfers: [String: WCSessionUserInfoTransfer] = [:]
    @MainActor private weak var model: WatchModel?

    private var session: WCSession? { WCSession.isSupported() ? .default : nil }

    @MainActor func start(into model: WatchModel) {
        self.model = model
        model.restore(WatchFiles.uncounted)
        model.keep = { uncounted in
            WatchFiles.uncounted = uncounted
            WidgetCenter.shared.reloadTimelines(ofKind: "habit-today")
        }
        WatchLogIntent.log = { [weak model] id in
            guard let model, let habit = model.habits.first(where: { $0.id == id }) else { return }
            model.log(habit)
        }
        logInbox()
        guard let session, session.delegate == nil else { return }
        session.delegate = self
        session.activate()
    }

    func send(_ message: WatchMessage) {
        guard let session, session.activationState == .activated else {
            lock.withLock { waiting.append(message) }
            return
        }
        let transfer = session.transferUserInfo(message.dictionary)
        if message.op == .log { lock.withLock { transfers[message.id] = transfer } }
    }

    func send(_ answer: WatchCheckInAnswer) async -> Bool {
        guard let session, session.activationState == .activated, session.isReachable else { return false }
        let dictionary = answer.dictionary
        return await withCheckedContinuation { continuation in
            let once = Once(continuation)
            session.sendMessage(
                dictionary, replyHandler: { reply in once.resume(reply["ok"] as? Bool == true) },
                errorHandler: { _ in once.resume(false) })
        }
    }

    func cancel(id: String) -> Bool {
        lock.withLock {
            if let index = waiting.firstIndex(where: { $0.id == id }) {
                waiting.remove(at: index)
                return true
            }
            guard let transfer = transfers.removeValue(forKey: id), transfer.isTransferring else { return false }
            transfer.cancel()
            return true
        }
    }

    @MainActor private func take(_ context: WatchContext, _ extras: WatchExtras) {
        model?.take(context.dictionary.merging(extras.dictionary) { kept, _ in kept })
        WatchFiles.save(context: context, extras: extras)
        WidgetCenter.shared.reloadAllTimelines()
        logInbox()
    }

    /// Control taps made while the app was not running, once their habits are known.
    @MainActor private func logInbox() {
        guard let model, model.signedIn else { return }
        for id in WatchLogInbox.drain() {
            if let habit = model.habits.first(where: { $0.id == id }) { model.log(habit) }
        }
    }

    private func handWaiting() {
        let pending = lock.withLock {
            defer { waiting.removeAll() }
            return waiting
        }
        for message in pending { send(message) }
    }

    private func received(_ dictionary: [String: Any]) {
        guard let context = WatchContext(dictionary: dictionary) else { return }
        let extras = WatchExtras(dictionary: dictionary)
        // No `train` key means no sessions; a signed-out context carries none.
        let today = context.uid == nil ? nil : TrainToday(dictionary: dictionary)
        Task { @MainActor in
            self.take(context, extras)
            WatchWorkout.shared.take(today)
            WatchWorkout.shared.sayEnds(to: context.uid)
        }
    }
}

extension WatchSession: WCSessionDelegate {
    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        guard activationState == .activated else { return }
        received(session.receivedApplicationContext)
        handWaiting()
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        received(applicationContext)
    }

    /// The phone's words by the second road, for when the mirrored session is down.
    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) { word(message) }

    /// The ones that must arrive whenever that is: a session's end, that one is logged, an account erased.
    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        guard let uid = userInfo[LiveMessage.erasedKey] as? String else { return word(userInfo) }
        Task { @MainActor in TrainFiles.ends.removeAll { $0.uid == uid } }
        lock.withLock { waiting.removeAll { $0.uid == uid } }
        for transfer in session.outstandingUserInfoTransfers {
            let end = (transfer.userInfo[LiveMessage.endedKey] as? Data).flatMap(LiveMessage.init(data:))
            if (end?.uid ?? WatchMessage(dictionary: transfer.userInfo)?.uid) == uid { transfer.cancel() }
        }
    }

    private func word(_ dictionary: [String: Any]) {
        guard let data = (dictionary[LiveMessage.cueKey] ?? dictionary[LiveMessage.wordKey]) as? Data,
            let message = LiveMessage(data: data)
        else { return }
        Task { @MainActor in WatchWorkout.shared.took(linked: message) }
    }
}

/// Resumes a continuation once, from whichever handler WatchConnectivity calls.
private final class Once: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Bool, Never>?

    init(_ continuation: CheckedContinuation<Bool, Never>) { self.continuation = continuation }

    func resume(_ value: Bool) {
        let continuation = lock.withLock {
            defer { self.continuation = nil }
            return self.continuation
        }
        continuation?.resume(returning: value)
    }
}
