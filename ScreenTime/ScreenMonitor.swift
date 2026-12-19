import DeviceActivity
import Foundation
import Wire

/// Woken silently as each step of the daily ladder is passed. It records the step and the time in the App Group and
/// nothing else: no key, no app names, no minutes.
final class ScreenMonitor: DeviceActivityMonitor {
    override func eventDidReachThreshold(_ event: DeviceActivityEvent.Name, activity: DeviceActivityName) {
        super.eventDidReachThreshold(event, activity: activity)
        guard let step = ScreenLadder.step(event: event.rawValue),
            let group = FileManager.default.containerURL(
                forSecurityApplicationGroupIdentifier: "group.com.screendead.penchant")
        else { return }
        ScreenCrossingLog.append(
            ScreenCrossing(step: step, atMs: Int64(Date().timeIntervalSince1970 * 1000)), in: group)
    }
}
