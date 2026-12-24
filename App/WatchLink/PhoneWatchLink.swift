import Foundation
import WatchConnectivity
import Wire

/// The iPhone's end of WatchConnectivity: the only file on the phone that imports it. It pushes the context,
/// checks each message against the signed-in uid, and hands logs, undos and check-in answers to `SurfaceHost`.
final class PhoneWatchLink: NSObject, WatchLinking, @unchecked Sendable {
    private let lock = NSLock()
    private let session: WCSession? = WCSession.isSupported() ? .default : nil

    private let requestStream: AsyncStream<ActionRequest>
    private let requestSink: AsyncStream<ActionRequest>.Continuation
    private let answerStream: AsyncStream<WatchCheckInDelivery>
    private let answerSink: AsyncStream<WatchCheckInDelivery>.Continuation

    /// The last context and extras the app wanted on the Watch; sent again whenever the session can take it, since
    /// `SurfaceFeed` pushes only on change.
    private var wanted: (context: WatchContext, extras: WatchExtras)?
    private let intake = WatchIntake()
    private var activationWaiters: [CheckedContinuation<Void, Never>] = []

    /// One per process: each instance becomes WCSession's delegate.
    static let shared = PhoneWatchLink()

    override private init() {
        (requestStream, requestSink) = AsyncStream.makeStream(of: ActionRequest.self)
        (answerStream, answerSink) = AsyncStream.makeStream(of: WatchCheckInDelivery.self)
        super.init()
        // Queued transfers arrive right after activation, so activate before anyone asks for a stream.
        session?.delegate = self
        session?.activate()
        NotificationCenter.default.addObserver(forName: LiveMirror.trainChanged, object: nil, queue: nil) { [weak self] _ in
            self?.send()
        }
    }

    func status() async -> WatchStatus {
        guard let session else { return .none }
        await activated(within: .seconds(2))
        guard session.activationState == .activated else { return .none }
        return WatchStatus(paired: session.isPaired, appInstalled: session.isWatchAppInstalled)
    }

    func push(_ context: WatchContext, extras: WatchExtras) async {
        lock.withLock { wanted = (context, extras) }
        send()
        hand(intake.signedIn(as: context.uid))
    }

    /// The account was erased: what the wrist logged for it goes here, and on the Watch when it next hears.
    func erased(_ uid: String) {
        intake.erased(uid)
        if let session, session.activationState == .activated, session.isWatchAppInstalled {
            session.transferUserInfo([LiveMessage.erasedKey: uid])
        }
    }

    func requests() -> AsyncStream<ActionRequest> { requestStream }
    func finished(_ request: ActionRequest) {
        intake.finished(request)
        Task { @MainActor in WatchWake.end() }
    }
    func checkInAnswers() -> AsyncStream<WatchCheckInDelivery> { answerStream }

    private func hand(_ requests: [ActionRequest]) {
        for request in requests {
            Task { @MainActor in WatchWake.begin() }
            requestSink.yield(request)
        }
    }

    /// The application context: `context` under its version 1 key, the extras under keys an older Watch ignores, and
    /// today's sessions under `train` only while signed in and for the context's day.
    static func dictionary(_ context: WatchContext, _ extras: WatchExtras, train: TrainToday? = nil) -> [String: Any] {
        var dictionary = context.dictionary.merging(extras.dictionary) { kept, _ in kept }
        if let train, context.uid != nil, train.day == context.day, !train.sessions.isEmpty {
            dictionary[TrainToday.key] = train.data
        }
        return dictionary
    }

    /// The request a valid message from `uid`'s Watch makes, or nil for another account's.
    static func request(_ message: WatchMessage, uid: String?) -> ActionRequest? {
        guard let uid, uid == message.uid else { return nil }
        return ActionRequest(
            kind: message.op == .log ? .log : .undo, requestId: message.id, habitId: message.viceID,
            madeAt: message.at, via: .watch)
    }

    private func send() {
        guard let session, session.activationState == .activated, session.isPaired, session.isWatchAppInstalled,
            let wanted = lock.withLock({ wanted })
        else { return }
        do {
            try session.updateApplicationContext(
                Self.dictionary(wanted.context, wanted.extras, train: LiveMirror.published))
        } catch {
            // The habits must reach the Watch even if the new keys are refused.
            try? session.updateApplicationContext(wanted.context.dictionary)
        }
    }

    private func activated(within patience: Duration) async {
        guard session?.activationState != .activated else { return }
        await withTaskGroup(of: Void.self) { group in
            group.addTask { [self] in
                await withCheckedContinuation { continuation in
                    let now = lock.withLock { () -> Bool in
                        if self.session?.activationState == .activated { return true }
                        activationWaiters.append(continuation)
                        return false
                    }
                    if now { continuation.resume() }
                }
            }
            group.addTask { try? await Task.sleep(for: patience) }
            await group.next()
            group.cancelAll()
            wakeWaiters()
        }
    }

    private func wakeWaiters() {
        let waiters = lock.withLock {
            defer { activationWaiters.removeAll() }
            return activationWaiters
        }
        for waiter in waiters { waiter.resume() }
    }
}

extension PhoneWatchLink: WCSessionDelegate {
    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        wakeWaiters()
        send()
    }

    func sessionDidBecomeInactive(_ session: WCSession) {}

    func sessionDidDeactivate(_ session: WCSession) { session.activate() }

    func sessionWatchStateDidChange(_ session: WCSession) { send() }

    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        if let data = (userInfo[LiveMessage.endedKey] ?? userInfo[LiveMessage.failedKey]) as? Data {
            Task { @MainActor in
                // Woken for it, the app needs time to open the journal and write the log.
                WatchWake.begin()
                LiveMirror.shared.heard(data)
                try? await Task.sleep(for: .seconds(20))
                WatchWake.end()
            }
            return
        }
        guard let message = WatchMessage(dictionary: userInfo) else { return }
        hand(intake.receive(message))
        // Before the app has said who is signed in, the wake must last until it has.
        Task { @MainActor [intake] in
            guard !intake.isEmpty else { return }
            WatchWake.begin()
            try? await Task.sleep(for: .seconds(20))
            WatchWake.end()
        }
    }

    /// The workout's second road, sent with no reply: marks, taps, the Watch's state with no mirror, a failed start.
    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        for key in [LiveMessage.failedKey, LiveMessage.markKey, LiveMessage.stateKey, LiveMessage.commandKey] {
            guard let data = message[key] as? Data else { continue }
            Task { @MainActor in LiveMirror.shared.heard(data) }
        }
    }

    func session(
        _ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void
    ) {
        guard let answer = WatchCheckInAnswer(dictionary: message) else {
            replyHandler(["ok": false])
            return
        }
        nonisolated(unsafe) let reply = replyHandler
        Task { @MainActor in WatchWake.begin() }
        answerSink.yield(
            WatchCheckInDelivery(answer: answer) { saved in
                reply(["ok": saved])
                Task { @MainActor in WatchWake.end() }
            })
    }
}
