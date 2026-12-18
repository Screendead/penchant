import DeviceActivity
import Foundation
import UserNotifications

// Writes each callback to the App Group (file and UserDefaults) and posts a
// local notification. The notification is the third channel: it shows the
// extension ran even if both App Group writes were dropped.
final class ProbeMonitor: DeviceActivityMonitor {
    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        note("intervalDidStart")
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        note("intervalDidEnd")
    }

    override func eventDidReachThreshold(_ event: DeviceActivityEvent.Name, activity: DeviceActivityName) {
        super.eventDidReachThreshold(event, activity: activity)
        note(event.rawValue)
    }

    private func note(_ event: String) {
        let seen = ScreenTimeLog.record(event)
        let content = UNMutableNotificationContent()
        content.title = "Probe: Screen Time"
        content.body = "Extension ran: \(event). \(seen)"
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: "probe.st.\(event).\(Date().timeIntervalSince1970)",
                                  content: content, trigger: nil))
    }
}
