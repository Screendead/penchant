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
        Task { await removeOlderApps() }
    }

    /// The older app's notifications, waiting and shown, on every launch: it may have run since the last one. Every one
    /// of this app's carries its kind.
    private func removeOlderApps() async {
        func older(_ request: UNNotificationRequest) -> Bool { request.content.userInfo[Self.kindKey] == nil }
        let waiting = await center.pendingNotificationRequests().filter(older).map(\.identifier)
        if !waiting.isEmpty { center.removePendingNotificationRequests(withIdentifiers: waiting) }
        let shown = await center.deliveredNotifications().map(\.request).filter(older).map(\.identifier)
        if !shown.isEmpty { center.removeDeliveredNotifications(withIdentifiers: shown) }
    }

    // MARK: Lock Screen actions

    private static let answerPrefix = "answer."
    private static let outcomePrefix = "outcome."
    private static let weighAction = "weigh"
    private static let laterAction = "later"
    private static let askedKey = "asked"

    /// Every action but "Later" brings the app to the front: a check-in's answer is followed by how the person feels. Each
    /// carries no more than the notification's id.
    static var categories: Set<UNNotificationCategory> {
        let answers = (0...5).map {
            UNNotificationAction(
                identifier: answerPrefix + "\($0)", title: $0 == 0 ? "0 \u{00B7} none" : $0 == 5 ? "5 \u{00B7} couldn\u{2019}t not" : "\($0)",
                options: [.foreground])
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
            UNNotificationCategory(
                identifier: PlannedNotification.Kind.weighIn.rawValue,
                actions: [
                    UNNotificationAction(identifier: weighAction, title: "Log weight", options: [.foreground]),
                    UNNotificationAction(identifier: laterAction, title: "Later", options: []),
                ], intentIdentifiers: []),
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
        content.userInfo = [Self.kindKey: n.kind.rawValue, Self.askedKey: n.fireAt.timeIntervalSince1970]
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
            if action == Self.laterAction || action == UNNotificationDismissActionIdentifier { return completionHandler() }
            tap.askedAt = (request.content.userInfo[Self.askedKey] as? Double).map(Date.init(timeIntervalSince1970:))
            if action.hasPrefix(Self.answerPrefix) { tap.answer = Int(action.dropFirst(Self.answerPrefix.count)) }
            if action.hasPrefix(Self.outcomePrefix) {
                tap.outcome = UrgeOutcome(rawValue: String(action.dropFirst(Self.outcomePrefix.count)))
            }
            deliver(tap)
        } else if let tap = OldApp.tap(
            payload: request.content.userInfo["payload"] as? String, action: response.actionIdentifier, id: request.identifier)
        {
            deliver(tap)
        }
        completionHandler()
    }

    private func deliver(_ tap: NotificationTap) {
        lock.withLock {
            if sinks.isEmpty { waiting.append(tap) } else { sinks.values.forEach { $0.yield(tap) } }
        }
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
