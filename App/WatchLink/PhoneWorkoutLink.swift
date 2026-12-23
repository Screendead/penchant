import Foundation
import HealthKit
import WatchConnectivity
import Wire

/// The iPhone's end of the Watch's workout channel. The Watch owns the workout and mirrors its session here; this opens
/// the Watch app, holds the mirrored session and carries words between the Watch and `SessionHost`, which decides what
/// each one means. It keeps nothing of a session itself.
///
/// Out: `begin`, `cue`, `end`, `clear`, `logged`, and a `command` of pause or resume. Into `messages()`: the Watch's
/// words as sent, and its workout's state where the mirrored session tells it first. One listener.
final class PhoneWorkoutLink: WatchWorkoutLinking, @unchecked Sendable {
    init() {
        Task { @MainActor in LiveMirror.shared.listen() }
    }

    func push(_ today: TrainToday) async { await LiveMirror.shared.publish(today) }
    func open(_ begin: LiveMessage) async -> Bool { await LiveMirror.shared.open(begin) }
    func send(_ message: LiveMessage) async { await LiveMirror.shared.send(message) }
    func messages() -> AsyncStream<LiveMessage> { LiveMirror.events }
}

@MainActor final class LiveMirror: NSObject {
    static let shared = LiveMirror()

    /// An hour of readings at one every 5 s, held until the engine listens.
    nonisolated static let (events, sink) = AsyncStream.makeStream(
        of: LiveMessage.self, bufferingPolicy: .bufferingNewest(720))
    /// Posted when today's sessions change, so `PhoneWatchLink` sends the context again.
    nonisolated static let trainChanged = Notification.Name("penchant.watch.train")

    /// `startWatchApp`'s answer never comes with the Watch off.
    private static let answerWait: Duration = .seconds(25)

    private let store = HKHealthStore()
    private var session: HKWorkoutSession?
    /// The Watch's last word over this mirrored session: whose workout it is.
    private var last: LiveMessage?
    /// When each tap on the wrist lately heard was made: it comes by both roads.
    private var taps: [Double] = []

    func listen() {
        store.workoutSessionMirroringStartHandler = { session in
            let box = MirroredBox(session: session)
            Task { @MainActor in LiveMirror.shared.took(box.session) }
        }
    }

    /// Kept in the App Group under the frozen phone's key, so a launch in the background still sends it.
    func publish(_ today: TrainToday) {
        let defaults = UserDefaults(suiteName: AppGroup.id)
        if today.sessions.isEmpty || TrainToday(data: today.data) == nil {
            defaults?.removeObject(forKey: TrainToday.groupKey)
        } else {
            defaults?.set(today.data, forKey: TrainToday.groupKey)
        }
        NotificationCenter.default.post(name: Self.trainChanged, object: nil)
    }

    /// Today's sessions as last published, for the context.
    nonisolated static var published: TrainToday? {
        UserDefaults(suiteName: AppGroup.id)?.data(forKey: TrainToday.groupKey).flatMap(TrainToday.init(data:))
    }

    // MARK: To the Watch

    /// The Health question was put before this (`SessionHost.askHealth`), so no sheet uses up the wait.
    func open(_ begin: LiveMessage) async -> Bool {
        guard HKHealthStore.isHealthDataAvailable(),
            store.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized
        else { return false }
        let planned = Self.published?.sessions.first { $0.id == begin.id }
        let configuration = HKWorkoutConfiguration(
            TrainActivity(kind: begin.kind ?? planned?.kind ?? "easy", activity: begin.activity ?? planned?.activity))
        return await withCheckedContinuation { continuation in
            let answer = FirstAnswer(continuation)
            store.startWatchApp(with: configuration) { ok, _ in answer.give(ok) }
            Task {
                try? await Task.sleep(for: Self.answerWait)
                answer.give(false)
            }
        }
    }

    func send(_ message: LiveMessage) {
        switch message.kindRead {
        case .cue:
            mirror(message.data)
            // And by the second road, for when the mirror is down: the Watch keeps the newer of the two.
            relay([LiveMessage.cueKey: message.data])
        case .command:
            guard let session else { return relay([LiveMessage.wordKey: message.data]) }
            message.command == .pause ? session.pause() : session.resume()
        case .end:
            guard let session, isAbout(message) else {
                relay([LiveMessage.wordKey: message.data])
                return queue(message)
            }
            mirror(message.data)
            // The Watch saves and ends once its session has stopped; this stops it even if the message is lost.
            session.stopActivity(with: Date())
        case .logged:
            queue(message)
        default:
            session == nil ? relay([LiveMessage.wordKey: message.data]) : mirror(message.data)
        }
    }

    /// The mirrored session is the workout `message` names. One that has said nothing yet may be any.
    private func isAbout(_ message: LiveMessage) -> Bool {
        guard let last else { return false }
        return last.run == nil ? last.id == message.id : last.run == message.run
    }

    private func mirror(_ data: Data) {
        session?.sendToRemoteWorkoutSession(data: data) { _, _ in }
    }

    private func relay(_ words: [String: Any]) {
        guard let watch, watch.isReachable else { return }
        watch.sendMessage(words, replyHandler: nil, errorHandler: nil)
    }

    /// Arrives whenever the Watch is next in reach, whatever becomes of this app.
    private func queue(_ message: LiveMessage) { watch?.transferUserInfo([LiveMessage.wordKey: message.data]) }

    private var watch: WCSession? {
        guard WCSession.isSupported() else { return nil }
        let watch = WCSession.default
        return watch.activationState == .activated && watch.isWatchAppInstalled ? watch : nil
    }

    // MARK: From the Watch

    /// A word by WatchConnectivity, the road that is there when the mirror is not.
    func heard(_ data: Data) {
        if let message = LiveMessage(data: data) { took(message) }
    }

    /// A mirrored session from the Watch: the first of a workout, or the next after the link dropped.
    private func took(_ mirrored: HKWorkoutSession) {
        session = mirrored
        last = nil
        mirrored.delegate = self
        // The Watch answers with whose workout it is and how it stands.
        mirror(LiveMessage(.hello).data)
    }

    private func took(_ message: LiveMessage) {
        switch message.kindRead {
        case .mark:
            guard let at = message.at, Date().timeIntervalSince1970 - at < 20 else { return }
        case .command, .stop:
            if let at = message.at {
                guard !taps.contains(at) else { return }
                taps = (taps + [at]).suffix(16)
            }
        default: break
        }
        Self.sink.yield(message)
    }

    /// The mirrored session's own state, for when it comes before the Watch's word or that word is lost.
    private func tell(_ state: String) {
        guard let last, last.kindRead != .ended else { return }
        var now = LiveMessage(.state)
        now.st = state
        now.id = last.id
        now.run = last.run
        now.uid = last.uid
        now.t0 = last.t0
        now.by = last.by
        Self.sink.yield(now)
    }

    private func isCurrent(_ ref: ObjectIdentifier) -> Bool { session.map(ObjectIdentifier.init) == ref }

    fileprivate func changed(_ ref: ObjectIdentifier, to state: HKWorkoutSessionState) {
        guard isCurrent(ref) else { return }
        switch state {
        case .running: tell("running")
        case .paused: tell("paused")
        case .ended:
            // The Watch's own word says how it ended and normally comes first. `last` outlives the session, which goes now.
            Task {
                try? await Task.sleep(for: .seconds(3))
                if session == nil || isCurrent(ref) { tell("ended") }
            }
        // A stopped session is not yet an ended workout: the Watch saves it first and says how.
        default: break
        }
    }

    fileprivate func received(_ messages: [LiveMessage], from ref: ObjectIdentifier) {
        for message in messages {
            if isCurrent(ref), message.by != nil { last = message }
            took(message)
        }
    }

    /// The Watch ended the workout, or the link dropped: after a drop the start handler brings a new session.
    fileprivate func disconnected(_ ref: ObjectIdentifier) {
        if isCurrent(ref) { session = nil }
    }
}

extension LiveMirror: HKWorkoutSessionDelegate {
    nonisolated func workoutSession(
        _ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState,
        from fromState: HKWorkoutSessionState, date: Date
    ) {
        let ref = ObjectIdentifier(workoutSession)
        Task { @MainActor in changed(ref, to: toState) }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {}

    nonisolated func workoutSession(
        _ workoutSession: HKWorkoutSession, didReceiveDataFromRemoteWorkoutSession data: [Data]
    ) {
        let ref = ObjectIdentifier(workoutSession)
        let messages = data.compactMap { LiveMessage(data: $0) }
        Task { @MainActor in received(messages, from: ref) }
    }

    nonisolated func workoutSession(
        _ workoutSession: HKWorkoutSession, didDisconnectFromRemoteDeviceWithError error: Error?
    ) {
        let ref = ObjectIdentifier(workoutSession)
        Task { @MainActor in disconnected(ref) }
    }
}

/// Carries a mirrored session onto the main actor, where alone it is used.
private struct MirroredBox: @unchecked Sendable { let session: HKWorkoutSession }

/// Two may answer a start, the system and the clock: the first counts.
private final class FirstAnswer: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Bool, Never>?

    init(_ continuation: CheckedContinuation<Bool, Never>) { self.continuation = continuation }

    func give(_ opened: Bool) {
        let waiting = lock.withLock {
            defer { continuation = nil }
            return continuation
        }
        waiting?.resume(returning: opened)
    }
}
