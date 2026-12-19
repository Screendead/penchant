import Foundation
import SwiftUI

/// What a feature asks Health for, each asked beside the feature that needs it, never at launch.
enum HealthTopic: String, CaseIterable, Sendable {
    case sleep, heart, activity, workouts, body, mindful, stateOfMind, cycle
}

/// HealthKit never says what was allowed to be read, so "Connected" means asked and answered.
enum HealthAccess: Equatable, Sendable { case unavailable, notAsked, connected }

struct BodyMassReading: Equatable, Sendable {
    let kg: Double
    let at: Date
}

/// Apple Health behind one seam: `HealthSource` in `App/Health` is the only code that imports HealthKit. Nothing
/// read leaves the device.
protocol HealthReading: Sendable {
    func access(_ topic: HealthTopic) async -> HealthAccess
    /// Shows the system's sheet for `topic`'s types. True once it was answered.
    func connect(_ topic: HealthTopic) async -> Bool
    /// The newest body mass Health holds, for the Weight page.
    func latestBodyMass() async -> BodyMassReading?
    /// Brings the sealed `health-daily` device file up to date for every connected topic.
    func refresh() async
}

/// Answers as if every topic in `connected` had been asked.
actor PreviewHealth: HealthReading {
    private var connected: Set<HealthTopic>
    private let bodyMass: BodyMassReading?

    init(connected: Set<HealthTopic> = [], bodyMass: BodyMassReading? = nil) {
        self.connected = connected
        self.bodyMass = bodyMass
    }

    func access(_ topic: HealthTopic) -> HealthAccess { connected.contains(topic) ? .connected : .notAsked }
    func connect(_ topic: HealthTopic) -> Bool {
        connected.insert(topic)
        return true
    }
    func latestBodyMass() -> BodyMassReading? { connected.contains(.body) ? bodyMass : nil }
    func refresh() {}
}

extension EnvironmentValues {
    @Entry var health: any HealthReading = PreviewHealth()
}
