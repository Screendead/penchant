import Engine
import Foundation
import Store
import SwiftUI

/// What a feature asks Health for, each asked beside the feature that needs it, never at launch.
enum HealthTopic: String, CaseIterable, Codable, Sendable {
    case sleep, heart, activity, workouts, body, mindful, stateOfMind, cycle
}

/// HealthKit never says what was allowed to be read, so "Connected" means asked and answered.
enum HealthAccess: Equatable, Sendable { case unavailable, notAsked, connected }

struct BodyMassReading: Equatable, Sendable {
    let kg: Double
    let at: Date
}

/// The signed-in journal's files for Health: which topics were asked, and the daily values. Both sit under the
/// directory sign-out deletes, so another account on this phone is asked again. Nil files (renders, no key yet)
/// read as never asked.
struct HealthFiles: Sendable {
    let uid: String
    let asked: SealedDeviceFile?
    let daily: SealedDeviceFile?
}

extension JournalModel {
    var healthFiles: HealthFiles {
        HealthFiles(uid: uid, asked: deviceFile(.healthAsked), daily: deviceFile(.healthDaily))
    }
}

/// Each day's values by metric id (`inputs-inventory.md` section 7), keyed by local day `yyyy-MM-dd`. Sleep is
/// filed under the day the night ends; onset and end are minutes from that day's midnight.
struct HealthDaily: Codable, Equatable, Sendable {
    var days: [String: [String: Double]] = [:]
}

/// Whether Health lets Penchant write one type. HealthKit does tell an app this, unlike what it may read.
enum HealthWritePermission: Equatable, Sendable { case notAsked, refused, allowed }

/// Writing the entries of the habits the person chose to Apple Health. Nothing of these types is ever read, and a
/// failure here never reaches the journal: each call answers false and is tried again at the next change.
protocol HealthWriting: Sendable {
    var available: Bool { get }
    /// HealthKit answers in its own time and holds the caller until it does, so never asked on the main thread.
    @concurrent func permission(_ kind: HealthWriteKind) async -> HealthWritePermission
    /// Shows the system's sheet for that one type, if it was never answered. True when Penchant may write it.
    func request(_ kind: HealthWriteKind) async -> Bool
    /// Saves the entry's sample, replacing the one with its identifier.
    func write(_ sample: HealthSample, entry id: String, version: Int64) async -> Bool
    /// Removes the entry's sample, if Penchant wrote one. True when none is left that Penchant may remove.
    func delete(entry id: String) async -> Bool
    /// Removes every sample Penchant wrote for the habit. False when Health would not let it.
    func delete(habit id: String) async -> Bool
}

/// Health for previews and tests: answers as told.
final class PreviewHealthWriter: HealthWriting, @unchecked Sendable {
    let available = true
    private let answer: HealthWritePermission

    init(_ answer: HealthWritePermission = .allowed) { self.answer = answer }

    @concurrent func permission(_ kind: HealthWriteKind) async -> HealthWritePermission { answer }
    func request(_ kind: HealthWriteKind) async -> Bool { answer == .allowed }
    func write(_ sample: HealthSample, entry id: String, version: Int64) async -> Bool { true }
    func delete(entry id: String) async -> Bool { true }
    func delete(habit id: String) async -> Bool { true }
}

/// A day's body from Health: its mass, and its fat as a share from 0.02 to 0.6.
struct BodyDay: Equatable, Sendable {
    var day: DayKey
    var kg: Double?
    var fat: Double?
}

/// Apple Health's readings behind one seam, `HealthSource`. Nothing read leaves the device but workouts, which join
/// the coach's sealed record as the older app keeps them.
protocol HealthReading: Sendable {
    func access(_ topic: HealthTopic, in files: HealthFiles) async -> HealthAccess
    /// Shows the system's sheet for `topic`'s types. True once it was answered.
    func connect(_ topic: HealthTopic, in files: HealthFiles) async -> Bool
    /// The same for several topics, on one sheet.
    func connect(_ topics: [HealthTopic], in files: HealthFiles) async -> Bool
    /// The newest body mass Health holds, for the Weight page; nil unless body was connected.
    func latestBodyMass(in files: HealthFiles) async -> BodyMassReading?
    /// Each day's mean body mass and body fat since `since`, oldest first, for the Weight page; none unless body was
    /// connected.
    func bodyDays(since: Date, in files: HealthFiles) async -> [BodyDay]
    /// Workouts begun since `since`, oldest first; none unless workouts was connected.
    func workouts(since: Date, in files: HealthFiles) async -> [HealthWorkout]
    /// Brings the sealed `health-daily` device file up to date for every connected topic.
    /// The heart rate between two moments, a mean every so many seconds; a stretch without a reading is left out.
    func heart(from: Date, to: Date, every seconds: Int, in files: HealthFiles) async -> [HeartPoint]
    func refresh(_ files: HealthFiles) async
    /// Registers background delivery for the connected topics, calling `refresh` when Health has new samples.
    /// Called once each time a journal opens.
    func observe(_ files: HealthFiles) async
}

extension HealthReading {
    func connect(_ topics: [HealthTopic], in files: HealthFiles) async -> Bool {
        for topic in topics where await !connect(topic, in: files) { return false }
        return true
    }
    func observe(_ files: HealthFiles) async {}
    func bodyDays(since: Date, in files: HealthFiles) async -> [BodyDay] { [] }
    func workouts(since: Date, in files: HealthFiles) async -> [HealthWorkout] { [] }
    func heart(from: Date, to: Date, every seconds: Int, in files: HealthFiles) async -> [HeartPoint] { [] }
}

/// Answers as if every topic in `connected` had been asked.
actor PreviewHealth: HealthReading {
    private var connected: Set<HealthTopic>
    private let bodyMass: BodyMassReading?

    init(connected: Set<HealthTopic> = [], bodyMass: BodyMassReading? = nil) {
        self.connected = connected
        self.bodyMass = bodyMass
    }

    func access(_ topic: HealthTopic, in files: HealthFiles) -> HealthAccess {
        connected.contains(topic) ? .connected : .notAsked
    }
    func connect(_ topic: HealthTopic, in files: HealthFiles) -> Bool {
        connected.insert(topic)
        return true
    }
    func latestBodyMass(in files: HealthFiles) -> BodyMassReading? { connected.contains(.body) ? bodyMass : nil }
    func refresh(_ files: HealthFiles) {}
}

extension EnvironmentValues {
    @Entry var health: any HealthReading = PreviewHealth()
}
