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
    private let answerStream: AsyncStream<WatchCheckInAnswer>
    private let answerSink: AsyncStream<WatchCheckInAnswer>.Continuation

    /// The last context and extras the app wanted on the Watch; sent again whenever the session can take it, since
    /// `SurfaceFeed` pushes only on change.
    private var wanted: (context: WatchContext, extras: WatchExtras)?
    /// Messages that arrived before the app said who is signed in (a background launch).
    private var held: [WatchMessage] = []
    /// Watch log ids already handed on, newest last. An undo is honoured only for one of these: a delete for an
    /// entry that never arrived would be refused and shown as a failure.
    private var taken: [String]
    private var activationWaiters: [CheckedContinuation<Void, Never>] = []

    private static let takenKey = "watch.taken"
    private static let takenLimit = 200

    override init() {
        (requestStream, requestSink) = AsyncStream.makeStream(of: ActionRequest.self)
        (answerStream, answerSink) = AsyncStream.makeStream(of: WatchCheckInAnswer.self)
        taken = UserDefaults.standard.stringArray(forKey: Self.takenKey) ?? []
        super.init()
        // Queued transfers arrive right after activation, so activate before anyone asks for a stream.
        session?.delegate = self
        session?.activate()
    }

    func status() async -> WatchStatus {
        guard let session else { return .none }
        await activated(within: .seconds(2))
        guard session.activationState == .activated else { return .none }
        return WatchStatus(paired: session.isPaired, appInstalled: session.isWatchAppInstalled)
    }

    func push(_ context: WatchContext, extras: WatchExtras) async {
        let release: [WatchMessage] = lock.withLock {
            wanted = (context, extras)
            defer { held.removeAll() }
            return held
        }
        send()
        for message in release { accept(message) }
    }

    func requests() -> AsyncStream<ActionRequest> { requestStream }
    func checkInAnswers() -> AsyncStream<WatchCheckInAnswer> { answerStream }

    /// The frozen app's Watch sent milliseconds; this one sends seconds. No tap is before 1973 or after 5138.
    static func seconds(_ at: Double) -> Double { at > 100_000_000_000 ? at / 1000 : at }

    /// The application context: `context` under its version 1 key, the extras under keys an older Watch ignores.
    static func dictionary(_ context: WatchContext, _ extras: WatchExtras) -> [String: Any] {
        context.dictionary.merging(extras.dictionary) { kept, _ in kept }
    }

    /// The request a valid message from `uid`'s Watch makes, or nil for another account's.
    static func request(_ message: WatchMessage, uid: String?) -> ActionRequest? {
        guard let uid, uid == message.uid else { return nil }
        return ActionRequest(
            kind: message.op == .log ? .log : .undo, requestId: message.id, habitId: message.viceID,
            madeAt: seconds(message.at), via: .watch)
    }

    private func send() {
        guard let session, session.activationState == .activated, session.isPaired, session.isWatchAppInstalled,
            let wanted = lock.withLock({ wanted })
        else { return }
        do {
            try session.updateApplicationContext(Self.dictionary(wanted.context, wanted.extras))
        } catch {
            // The habits must reach the Watch even if the new keys are refused.
            try? session.updateApplicationContext(wanted.context.dictionary)
        }
    }

    private func activated(within patience: Duration) async {
        guard let session, session.activationState != .activated else { return }
        await withTaskGroup(of: Void.self) { group in
            group.addTask { [self] in
                await withCheckedContinuation { continuation in
                    let now = lock.withLock { () -> Bool in
                        if session.activationState == .activated { return true }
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

    private func accept(_ message: WatchMessage) {
        let request: ActionRequest? = lock.withLock {
            guard let wanted else {
                held.append(message)
                return nil
            }
            guard let request = Self.request(message, uid: wanted.context.uid) else { return nil }
            switch message.op {
            case .log:
                guard !taken.contains(message.id) else { return nil }
                taken = Array((taken + [message.id]).suffix(Self.takenLimit))
            case .undo:
                guard let index = taken.firstIndex(of: message.id) else { return nil }
                taken.remove(at: index)
            }
            UserDefaults.standard.set(taken, forKey: Self.takenKey)
            return request
        }
        if let request { requestSink.yield(request) }
    }

    private func accept(_ answer: WatchCheckInAnswer) -> Bool {
        let ok = lock.withLock {
            guard let wanted, wanted.extras.caps.contains(WatchExtras.checkInCap), let uid = wanted.context.uid
            else { return false }
            return uid == answer.uid
        }
        if ok { answerSink.yield(answer) }
        return ok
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
        guard let message = WatchMessage(dictionary: userInfo) else { return }
        accept(message)
    }

    func session(
        _ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void
    ) {
        guard let answer = WatchCheckInAnswer(dictionary: message) else {
            replyHandler(["ok": false])
            return
        }
        replyHandler(["ok": accept(answer)])
    }
}
