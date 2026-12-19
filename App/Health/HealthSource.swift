import Foundation
import HealthKit

/// Apple Health on the phone: the only file that imports HealthKit. Readings go to the sealed `health-daily`
/// device file and never leave the device.
struct HealthSource: HealthReading {
    func access(_ topic: HealthTopic) async -> HealthAccess { HKHealthStore.isHealthDataAvailable() ? .notAsked : .unavailable }
    func connect(_ topic: HealthTopic) async -> Bool { false }
    func latestBodyMass() async -> BodyMassReading? { nil }
    func refresh() async {}
}
