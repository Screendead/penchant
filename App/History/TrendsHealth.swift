import Engine
import Store
import SwiftUI

/// The Health measures Trends can draw under the line, by the daily file's metric ids: everything it holds a level of.
/// Mood is drawn from Penchant's own logs, and weight has a line of its own.
enum TrendsHealth: String, CaseIterable {
    case sleep = "sleepAsleep"
    case steps = "stepCount"
    case restingHeart = "restingHeartRate"
    case heartRateVariability = "heartRateVariabilitySDNN"
    case sleepingHeart = "sleepingHeartRate"
    case inBed = "sleepInBed"
    case awake = "sleepAwake"
    case core = "sleepCore"
    case deep = "sleepDeep"
    case rem = "sleepREM"
    case breathing = "respiratoryRate"
    case oxygen = "oxygenSaturation"
    case wristTemperature = "appleSleepingWristTemperature"
    case activeEnergy = "activeEnergyBurned"
    case workouts = "workoutMinutes"
    case mindful = "mindfulMinutes"

    /// Offered before Health is connected; the rest once there is something of them to draw.
    static let first: [TrendsHealth] = [.sleep, .steps, .restingHeart]

    var name: String {
        switch self {
        case .sleep: "Sleep"
        case .steps: "Steps"
        case .restingHeart: "Resting heart rate"
        case .heartRateVariability: "Heart rate variability"
        case .sleepingHeart: "Heart rate while asleep"
        case .inBed: "Time in bed"
        case .awake: "Time awake in the night"
        case .core: "Core sleep"
        case .deep: "Deep sleep"
        case .rem: "REM sleep"
        case .breathing: "Breathing rate"
        case .oxygen: "Blood oxygen"
        case .wristTemperature: "Wrist temperature"
        case .activeEnergy: "Active energy"
        case .workouts: "Workout time"
        case .mindful: "Mindful time"
        }
    }

    var topic: HealthTopic {
        switch self {
        case .sleep, .inBed, .awake, .core, .deep, .rem, .breathing, .wristTemperature: .sleep
        case .steps, .activeEnergy: .activity
        case .restingHeart, .sleepingHeart, .heartRateVariability, .oxygen: .heart
        case .workouts: .workouts
        case .mindful: .mindful
        }
    }

    private var minutesOfSleep: Bool {
        switch self {
        case .sleep, .inBed, .awake, .core, .deep, .rem: true
        default: false
        }
    }

    /// "7.2 h", "48 ms", "97.1%".
    func words(_ value: Double) -> String {
        func number(_ decimals: Int) -> String { value.formatted(.number.precision(.fractionLength(decimals))) }
        return switch self {
        case .sleep, .inBed, .awake, .core, .deep, .rem: "\(number(1)) h"
        case .steps: "\(number(0)) steps"
        case .restingHeart, .sleepingHeart: "\(number(1)) bpm"
        case .heartRateVariability: "\(number(0)) ms"
        case .breathing: "\(number(1)) breaths a minute"
        case .oxygen: "\(number(1))%"
        case .wristTemperature: "\(number(2)) \u{B0}C"
        case .activeEnergy: "\(number(0)) kcal"
        case .workouts, .mindful: "\(number(0)) min"
        }
    }

    /// Each day's value from the sealed daily file, sleep in hours and oxygen in percent.
    func days(_ files: HealthFiles) -> [DayValue] {
        guard let daily = files.daily?.read(HealthDaily.self) else { return [] }
        return daily.days.compactMap { key, row in
            guard let day = DayKey(parsing: key), let value = row[rawValue] else { return nil }
            return DayValue(day: day, value: minutesOfSleep ? value / 60 : self == .oxygen ? value * 100 : value)
        }
        .sorted { $0.day < $1.day }
    }

    /// The measures the daily file holds anything of.
    static func held(_ files: HealthFiles) -> Set<TrendsHealth> {
        guard let daily = files.daily?.read(HealthDaily.self) else { return [] }
        return Set(daily.days.values.reduce(into: Set<String>()) { $0.formUnion($1.keys) }.compactMap(TrendsHealth.init(rawValue:)))
    }
}
