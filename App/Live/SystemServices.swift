import Foundation
import Store
@preconcurrency import UserNotifications

extension Services {
    /// The services a running app uses. Speech, Vision and crash reporting are their owners' types.
    @MainActor static var live: Services {
        Services(
            notifier: SystemNotifier.shared, dictation: AppleSpeech(), labelReader: VisionLabelReader(),
            crash: CrashReports(), health: HealthSource(), healthWriter: HealthWriter(), watch: PhoneWatchLink.shared,
            coach: LiveCoachCalls.forThisBuild,
            reach: reaching, workouts: WorkoutSource(), watchWorkouts: PhoneWorkoutLink(),
            screenTime: ScreenTimeSource(), deviceOwner: LiveDeviceOwnerAuth(), diagnostics: LiveDiagnostics(),
            appLockStore: DefaultsAppLockStore(defaults: .standard))
    }
}

/// Local notifications through `UNUserNotificationCenter`. Nothing is sent to a server.
final class SystemNotifier: NSObject, Notifying, UNUserNotificationCenterDelegate, @unchecked Sendable {
    static let shared = SystemNotifier()

    private let lock = NSLock()
    private var sinks: [UUID: AsyncStream<NotificationTap>.Continuation] = [:]
    /// A tap that launched the app, before the shell listened.
    private var waiting: [NotificationTap] = []
    private static let kindKey = "kind"

    private var center: UNUserNotificationCenter { .current() }

    override private init() {
        super.init()
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.setNotificationCategories(Self.categories)
    }

    // MARK: Lock Screen actions

    private static let answerPrefix = "answer."
    private static let outcomePrefix = "outcome."

    /// A check-in's 0 to 5 answer where it shows, the app woken in the background to seal it with the key, which is
    /// readable after first unlock. Every other action brings the app to the front. Each carries no more than the
    /// notification's id.
    static var categories: Set<UNNotificationCategory> {
        let answers = (0...5).map {
            UNNotificationAction(identifier: answerPrefix + "\($0)", title: "\($0)", options: [])
        }
        let outcomes: [(UrgeOutcome, String)] = [(.passed, "Passed"), (.stillThere, "Still there"), (.hadOne, "Had one")]
        return [
            UNNotificationCategory(
                identifier: PlannedNotification.Kind.checkIn.rawValue, actions: answers, intentIdentifiers: []),
            UNNotificationCategory(
                identifier: PlannedNotification.Kind.stillThere.rawValue,
                actions: outcomes.map {
                    UNNotificationAction(identifier: outcomePrefix + $0.0.rawValue, title: $0.1, options: [.foreground])
                }, intentIdentifiers: []),
        ]
    }

    func permission() async -> NotifyPermission {
        switch await center.notificationSettings().authorizationStatus {
        case .notDetermined: .notAsked
        case .denied: .denied
        default: .allowed
        }
    }

    func ask() async -> Bool { (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false }

    func schedule(_ n: PlannedNotification) async {
        let content = UNMutableNotificationContent()
        content.title = n.title
        content.body = n.body
        // Nothing makes a sound (`today-and-needs.md` section 6) but a step changing in a session: the phone is in a
        // pocket, and the person's own chime switch says whether to.
        content.sound = n.kind == .sessionStep && StepSounds.soundsOn ? .default : nil
        content.interruptionLevel = .active
        content.categoryIdentifier = n.kind.rawValue
        // The Watch keeps this thread quiet while it taps the steps itself (`WatchAppDelegate`).
        if n.kind == .sessionStep { content.threadIdentifier = "train-player" }
        content.userInfo = [Self.kindKey: n.kind.rawValue]
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: n.fireAt)
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        try? await center.add(UNNotificationRequest(identifier: n.id, content: content, trigger: trigger))
    }

    func cancel(ids: [String]) async {
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }

    func cancelAll(of kind: PlannedNotification.Kind) async {
        await cancel(ids: await pending().filter { $0.kind == kind }.map(\.id))
    }

    /// Delete account: nothing waits, and nothing shown stays on the Lock Screen.
    func cancelEverything() async {
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
    }

    func pending() async -> [PlannedNotification] {
        await center.pendingNotificationRequests().compactMap { request in
            guard let kind = (request.content.userInfo[Self.kindKey] as? String).flatMap(PlannedNotification.Kind.init),
                let next = (request.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate()
            else { return nil }
            return PlannedNotification(
                id: request.identifier, kind: kind, fireAt: next, title: request.content.title, body: request.content.body)
        }
    }

    func delivered() async -> [PlannedNotification] {
        await center.deliveredNotifications().compactMap { note in
            let request = note.request
            guard let kind = (request.content.userInfo[Self.kindKey] as? String).flatMap(PlannedNotification.Kind.init)
            else { return nil }
            return PlannedNotification(
                id: request.identifier, kind: kind, fireAt: note.date, title: request.content.title,
                body: request.content.body)
        }
    }

    func taps() -> AsyncStream<NotificationTap> {
        AsyncStream { continuation in
            let id = UUID()
            let held = lock.withLock {
                sinks[id] = continuation
                defer { waiting = [] }
                return waiting
            }
            held.forEach { continuation.yield($0) }
            continuation.onTermination = { [weak self] _ in self?.lock.withLock { self?.sinks[id] = nil } }
        }
    }

    // The completion-handler forms: the async ones are resumed off the main thread, which UIKit asserts on.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let request = response.notification.request
        if let kind = (request.content.userInfo[Self.kindKey] as? String).flatMap(PlannedNotification.Kind.init) {
            var tap = NotificationTap(id: request.identifier, kind: kind)
            let action = response.actionIdentifier
            if action.hasPrefix(Self.answerPrefix) { tap.answer = Int(action.dropFirst(Self.answerPrefix.count)) }
            if action.hasPrefix(Self.outcomePrefix) {
                tap.outcome = UrgeOutcome(rawValue: String(action.dropFirst(Self.outcomePrefix.count)))
            }
            if kind == .checkIn, let answer = tap.answer {
                // iOS may suspend the app once the handler is called, so it waits for the sealed write.
                let done = Completion(call: completionHandler)
                let answered = tap
                Task { @MainActor in
                    let outcome = await SurfaceHost.shared.answerCheckIn(
                        promptID: answered.id, answer: Int32(clamping: answer), at: Date())
                    // Not saved: the next open shows the check-in with this answer ready, held in memory only.
                    if outcome.result != .done { self.deliver(answered) }
                    done.call()
                }
                return
            }
            deliver(tap)
        }
        completionHandler()
    }

    private func deliver(_ tap: NotificationTap) {
        lock.withLock {
            if sinks.isEmpty { waiting.append(tap) } else { sinks.values.forEach { $0.yield(tap) } }
        }
    }

    private struct Completion: @unchecked Sendable {
        let call: () -> Void
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list])
    }
}

private var reaching: any Reaching {
    #if DEBUG
        // Opens the coach with no signal, to see what a message does then.
        if ProcessInfo.processInfo.environment["PENCHANT_NO_SIGNAL"] != nil { return FixedReach(online: false) }
    #endif
    return NetworkReach()
}
