import Foundation
import Store

// The training engine's own types, ported from the frozen app's `lib/train/model.dart`. The stored shapes
// (`TrainingProfile`, `SessionLog` and their enums) are Store's.

/// How a loaded variant is held: one dumbbell, one in each hand, a kettlebell.
public enum LoadKind: String, CaseIterable, Sendable { case db, db2, kb }

public enum TargetType: Sendable { case hrPctMax, rpe, rir, none }

public struct Target: Equatable, Sendable {
    public let type: TargetType
    public let low: Double
    public let high: Double

    public init(_ type: TargetType, _ low: Double = 0, _ high: Double = 0) {
        self.type = type
        self.low = low
        self.high = high
    }

    public static let none = Target(.none)
}

public struct BlockMove: Equatable, Sendable {
    public let variant: String
    public let seconds: Int
}

/// One step of a served plan: timed (`seconds`) or sets and reps.
public struct Block: Equatable, Sendable {
    public var name: String
    public var seconds: Int?
    public var sets: Int?
    public var reps: String?
    public var restSeconds: Int?
    public var target: Target = .none
    public var needs: Set<Equipment> = []
    public var cue: String?
    public var figure: String?
    public var howTo: [String] = []
    public var variant: String?
    public var kg: Double?
    public var load: LoadKind?
    public var moves: [BlockMove] = []
    /// The coach's own limits for this step; nil leaves it the defaults.
    public var bounds: StepBounds?
}

public struct BlockGroup: Equatable, Sendable {
    public var blocks: [Block]
    public var iterations: Int = 1
}

public struct SessionPlan: Equatable, Sendable {
    public var key: String
    public var kind: SessionKind
    public var title: String
    public var minutes: Int
    public var warmup: [Block] = []
    public var groups: [BlockGroup] = []
    public var cooldown: [Block] = []
    public var why: String?
    public var hrStop: Int?
}

extension TrainingProfile {
    var weekSetAt: Date { Date(timeIntervalSince1970: Double(weekSetAtMs) / 1000) }
}

extension SessionLog {
    /// Store reads and writes only real days, so `plannedFor` always parses.
    var plannedDay: DayKey { DayKey(parsing: plannedFor)! }
    public var loggedAt: Date? { loggedAtMs.map { Date(timeIntervalSince1970: Double($0) / 1000) } }
}

public enum ReadinessLevel: String, CaseIterable, Sendable { case go, easy, rest }

public struct Readiness: Equatable, Sendable {
    public let level: ReadinessLevel
    public let reasons: [String]

    public init(_ level: ReadinessLevel, _ reasons: [String] = []) {
        self.level = level
        self.reasons = reasons
    }

    public static let unknown = Readiness(.go)
}

/// A session with its day and time.
public struct ScheduledSession: Equatable, Sendable {
    public let plan: SessionPlan
    public let at: Date
    /// The session readiness replaced, when it did.
    public let swappedFrom: SessionPlan?
    /// `2026-12-10/1`: the table's day and its place in the day.
    public let ref: String?
}

extension DayModel {
    /// `minute` past local midnight on `day`, as a wall clock reads it.
    public func instant(_ day: DayKey, minute: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.date(
            from: DateComponents(year: day.year, month: day.month, day: day.day, hour: minute / 60, minute: minute % 60))!
    }

    /// ISO weekday of `day`, Monday 1 to Sunday 7.
    public func weekday(_ day: DayKey) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let w = calendar.component(.weekday, from: instant(day, minute: 12 * 60))
        return w == 1 ? 7 : w - 1
    }
}
