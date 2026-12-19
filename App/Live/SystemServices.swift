import Foundation
@preconcurrency import UserNotifications

extension Services {
    /// The services a running app uses. Speech, Vision and crash reporting are their owners' types.
    @MainActor static var live: Services {
        Services(
            notifier: SystemNotifier.shared, dictation: AppleSpeech(), labelReader: VisionLabelReader(),
            crash: CrashReports())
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
        UNUserNotificationCenter.current().delegate = self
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
        content.sound = .default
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

    func pending() async -> [PlannedNotification] {
        await center.pendingNotificationRequests().compactMap { request in
            guard let kind = (request.content.userInfo[Self.kindKey] as? String).flatMap(PlannedNotification.Kind.init),
                let next = (request.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate()
            else { return nil }
            return PlannedNotification(
                id: request.identifier, kind: kind, fireAt: next, title: request.content.title, body: request.content.body)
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
            let tap = NotificationTap(id: request.identifier, kind: kind)
            lock.withLock {
                if sinks.isEmpty { waiting.append(tap) } else { sinks.values.forEach { $0.yield(tap) } }
            }
        }
        completionHandler()
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}
