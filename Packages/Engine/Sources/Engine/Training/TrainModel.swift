import Foundation
import Store

// The training engine's own types, ported from the frozen app's `lib/train/model.dart`: only the fields the
// programme, the replay, readiness and the ledger read.

public enum SessionKind: String, CaseIterable, Sendable { case walk, easy, intervals, strength, snack }

public enum CardioActivity: String, CaseIterable, Sendable { case walking, running, cycling, elliptical, rowing, stairs }

public enum Equipment: String, CaseIterable, Sendable { case pullUpBar, dumbbells, kettlebell, band, bench, gym }

public enum SessionOutcome: String, CaseIterable, Sendable { case done, partial, skipped }

public enum Felt: String, CaseIterable, Sendable { case good, fine, drained, worse }

public enum LoadFeel: String, CaseIterable, Sendable { case easy, right, hard }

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

public struct TrainingProfile: Equatable, Sendable {
    public var weekSetAt: Date
    public var startedOn: DayKey
    public var startWeek: Int?
    public var trainAtMinute: Int
    /// ISO weekdays, Monday 1 to Sunday 7.
    public var weekdays: Set<Int>
    public var equipment: Set<Equipment>
    public var cardio: CardioActivity

    public init(
        weekSetAt: Date, startedOn: DayKey, startWeek: Int?, trainAtMinute: Int = 18 * 60,
        weekdays: Set<Int> = [1, 3, 5], equipment: Set<Equipment> = [], cardio: CardioActivity = .walking
    ) {
        self.weekSetAt = weekSetAt
        self.startedOn = startedOn
        self.startWeek = startWeek
        self.trainAtMinute = trainAtMinute
        self.weekdays = weekdays
        self.equipment = equipment
        self.cardio = cardio
    }
}

public struct SessionLog: Equatable, Sendable {
    public var id: String
    public var sessionKey: String
    public var plannedFor: DayKey
    public var outcome: SessionOutcome
    public var loggedAt: Date?
    public var feltAfter: Felt?
    public var feltNextDay: Felt?
    /// The feedback form's whole-session answer.
    public var feedbackLoad: LoadFeel?

    public init(
        id: String, sessionKey: String, plannedFor: DayKey, outcome: SessionOutcome, loggedAt: Date? = nil,
        feltAfter: Felt? = nil, feltNextDay: Felt? = nil, feedbackLoad: LoadFeel? = nil
    ) {
        self.id = id
        self.sessionKey = sessionKey
        self.plannedFor = plannedFor
        self.outcome = outcome
        self.loggedAt = loggedAt
        self.feltAfter = feltAfter
        self.feltNextDay = feltNextDay
        self.feedbackLoad = feedbackLoad
    }

    public var isSnack: Bool { sessionKey == "snack" || sessionKey.hasPrefix("snack-") }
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
