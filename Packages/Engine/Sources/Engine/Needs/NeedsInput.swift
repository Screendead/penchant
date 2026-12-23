import Foundation
import Store

/// What the Needs engine reads (`today-and-needs.md` section 2): the store's facts, the models' outputs and the
/// engine's only memory, `NeedState`. Plain values, so the function stays pure and every surface gets one list.
public struct NeedsInput: Sendable {
    public var habits: [NeedsHabit]
    /// In the journal's order.
    public var uses: [HabitUse]
    /// Days a `dayStates` mark says had none (`day.markClean`).
    public var cleanDays: Set<DayKey>
    public var sessions: [SessionFact]
    public var checkIns: CheckInFacts?
    public var urges: [UrgeFact]
    public var weighIn: WeighInFacts?
    public var dinnerToday: DinnerFact?
    /// Children (by document id) whose stored ladder step does not act for want of a confirm or a known chart.
    public var ladderUnconfirmed: [String] = []
    public var account: AccountFacts
    public var models: ModelOutputs

    public init(
        habits: [NeedsHabit], uses: [HabitUse], cleanDays: Set<DayKey> = [], sessions: [SessionFact] = [],
        checkIns: CheckInFacts? = nil, urges: [UrgeFact] = [], weighIn: WeighInFacts? = nil,
        dinnerToday: DinnerFact? = nil, account: AccountFacts = AccountFacts(), models: ModelOutputs = ModelOutputs()
    ) {
        self.habits = habits
        self.uses = uses
        self.cleanDays = cleanDays
        self.sessions = sessions
        self.checkIns = checkIns
        self.urges = urges
        self.weighIn = weighIn
        self.dinnerToday = dinnerToday
        self.account = account
        self.models = models
    }

    /// From the store's own records for the journal half.
    public init(habits: [Habit], entries: [Entry]) {
        self.init(habits: habits.map(NeedsHabit.init(habit:)), uses: entries.map(HabitUse.init(entry:)))
    }

    /// The next moment after `now` that a check-in, an urge or a session changes the list by itself. Everything else
    /// changes on a whole minute.
    public func nextEdge(after now: Date) -> Date? {
        var edges: [Date] = []
        for m in checkIns?.moments ?? [] where !m.answered && !m.withdrawn {
            edges += [m.at, m.at.addingTimeInterval(Needs.checkInOpenFor)]
        }
        for u in urges where u.followUpAccepted && !u.outcomeSaved {
            edges.append(u.at.addingTimeInterval(Needs.urgeFollowUpAfter))
        }
        for s in sessions {
            if let at = s.at { edges += [at.addingTimeInterval(-Needs.sessionShowsBefore), at] }
            if let done = s.doneAt {
                edges += [done.addingTimeInterval(Needs.morningCheckFrom), done.addingTimeInterval(Needs.afterSessionFor)]
            }
        }
        return edges.filter { $0 > now }.min()
    }
}

/// A habit as the status line names it.
public struct NeedsHabit: Hashable, Sendable {
    public let info: HabitInfo
    public let name: String
    public let unit: HabitUnit
    public let unitLabel: String?
    public let unitSingular: String?

    public init(info: HabitInfo, name: String, unit: HabitUnit = .item, unitLabel: String? = nil,
                unitSingular: String? = nil) {
        self.info = info
        self.name = name
        self.unit = unit
        self.unitLabel = unitLabel
        self.unitSingular = unitSingular
    }

    public init(habit: Habit) {
        self.init(info: HabitInfo(habit: habit), name: habit.name, unit: habit.unit, unitLabel: habit.unitLabel,
                  unitSingular: habit.unitSingular)
    }

    public var id: String { info.id }
}

/// One planned or done session: the plan's or the coach's (a walk it set counts).
public struct SessionFact: Hashable, Sendable {
    public let id: String
    /// "lower body".
    public let title: String
    public let minutes: Int
    public let day: DayKey
    /// Nil for an untimed session.
    public let at: Date?
    /// When it finished; nil while not done.
    public let doneAt: Date?
    public let declined: Bool
    public let feedbackSaved: Bool
    public let morningCheckAnswered: Bool

    public init(
        id: String, title: String, minutes: Int, day: DayKey, at: Date? = nil, doneAt: Date? = nil,
        declined: Bool = false, feedbackSaved: Bool = false, morningCheckAnswered: Bool = false
    ) {
        self.id = id
        self.title = title
        self.minutes = minutes
        self.day = day
        self.at = at
        self.doneAt = doneAt
        self.declined = declined
        self.feedbackSaved = feedbackSaved
        self.morningCheckAnswered = morningCheckAnswered
    }
}

/// The check-in schedule as the phone's sealed prompt file holds it.
public struct CheckInFacts: Hashable, Sendable {
    /// The window in local clock minutes, after quiet hours clip it.
    public let windowStart: Int
    public let windowEnd: Int
    public let moments: [CheckInMoment]

    public init(windowStart: Int = 9 * 60, windowEnd: Int = 21 * 60, moments: [CheckInMoment]) {
        self.windowStart = windowStart
        self.windowEnd = windowEnd
        self.moments = moments
    }
}

public struct CheckInMoment: Hashable, Sendable {
    public let id: String
    public let at: Date
    public let answered: Bool
    /// Withdrawn by "Turn off all reminders": never a Need.
    public let withdrawn: Bool

    public init(id: String, at: Date, answered: Bool = false, withdrawn: Bool = false) {
        self.id = id
        self.at = at
        self.answered = answered
        self.withdrawn = withdrawn
    }
}

/// An urge whose person accepted "Ask me in 15 minutes?".
public struct UrgeFact: Hashable, Sendable {
    public let id: String
    public let at: Date
    public let followUpAccepted: Bool
    public let outcomeSaved: Bool

    public init(id: String, at: Date, followUpAccepted: Bool, outcomeSaved: Bool = false) {
        self.id = id
        self.at = at
        self.followUpAccepted = followUpAccepted
        self.outcomeSaved = outcomeSaved
    }
}

public struct WeighInFacts: Hashable, Sendable {
    /// 0 for Monday through 6 for Sunday, as `DayKey.weekdayIndex`.
    public let weekdayIndex: Int
    public let lastWeight: Double?
    public let weighedToday: Bool

    public init(weekdayIndex: Int, lastWeight: Double?, weighedToday: Bool) {
        self.weekdayIndex = weekdayIndex
        self.lastWeight = lastWeight
        self.weighedToday = weighedToday
    }
}

/// The meal plan's dinner for today.
public struct DinnerFact: Hashable, Sendable {
    public let id: String
    public let name: String
    public let eaten: Bool

    public init(id: String, name: String, eaten: Bool = false) {
        self.id = id
        self.name = name
        self.eaten = eaten
    }
}

public struct AccountFacts: Hashable, Sendable {
    /// When the one consent was given in first run; nil when it was not.
    public var consentGivenAt: Date?
    public var emailVerified: Bool
    public var recoveryKeySavedAt: Date?
    public var lastBackupAt: Date?
    public var refusedWrites: Int
    public var oldestRefusedAt: Date?

    public init(
        consentGivenAt: Date? = nil, emailVerified: Bool = true, recoveryKeySavedAt: Date? = nil,
        lastBackupAt: Date? = nil, refusedWrites: Int = 0, oldestRefusedAt: Date? = nil
    ) {
        self.consentGivenAt = consentGivenAt
        self.emailVerified = emailVerified
        self.recoveryKeySavedAt = recoveryKeySavedAt
        self.lastBackupAt = lastBackupAt
        self.refusedWrites = refusedWrites
        self.oldestRefusedAt = oldestRefusedAt
    }
}

/// What `insights-and-models.md` publishes that the Needs and the strip read (its section 11).
public struct ModelOutputs: Hashable, Sendable {
    /// Read by the engine and by nothing here: the heavy-day question is cut (`cut-list.md`), so it makes no Need.
    public var heavyDayYesterday: Bool
    /// `callItOpen(week)`.
    public var callItOpen: Bool
    /// The kept report; nil before the first run.
    public var report: InsightsReport?
    /// The week whose card waits on the strip, by its Monday.
    public var weeklyCardReady: DayKey?
    /// The year whose cards are in season.
    public var yearReady: Int?
    /// A source a pattern or the coach waits for, asked once per reason.
    public var sourceWanted: InsightSource?
    /// Each waiting model's threshold and progress: "Patterns need 14 days with a check-in. You have 6."
    public var waitingFor: [ModelProgress]

    public init(
        heavyDayYesterday: Bool = false, callItOpen: Bool = false, report: InsightsReport? = nil,
        weeklyCardReady: DayKey? = nil, yearReady: Int? = nil, sourceWanted: InsightSource? = nil,
        waitingFor: [ModelProgress] = []
    ) {
        self.heavyDayYesterday = heavyDayYesterday
        self.callItOpen = callItOpen
        self.report = report
        self.weeklyCardReady = weeklyCardReady
        self.yearReady = yearReady
        self.sourceWanted = sourceWanted
        self.waitingFor = waitingFor
    }
}

/// A count against a threshold the model owns; copy reads both and types neither.
public struct ModelProgress: Hashable, Sendable {
    public enum Unit: String, Hashable, Sendable { case days, daysWithCheckIn }

    public let unit: Unit
    public let needs: Int
    public let has: Int

    public init(unit: Unit, needs: Int, has: Int) {
        self.unit = unit
        self.needs = needs
        self.has = has
    }

    public var line: String {
        switch unit {
        case .days: "Patterns need \(needs) days. You have \(has)."
        case .daysWithCheckIn: "Patterns need \(needs) days with a check-in. You have \(has)."
        }
    }
}

/// The engine's only memory, kept in a sealed device file.
public struct NeedState: Hashable, Sendable {
    /// Needs put away, and until when (`Date.distantFuture` for good).
    public var putAway: [NeedID: Date]
    /// The last "Not now" on the walk-through.
    public var notNow: NotNow?
    /// When a set-up Need was last answered or put away: the next comes no sooner than the day after.
    public var setUpClosedAt: Date?

    public init(putAway: [NeedID: Date] = [:], notNow: NotNow? = nil, setUpClosedAt: Date? = nil) {
        self.putAway = putAway
        self.notNow = notNow
        self.setUpClosedAt = setUpClosedAt
    }
}

public struct NotNow: Hashable, Sendable {
    public let at: Date
    /// The Closing Needs present when it was tapped.
    public let closing: Set<NeedID>

    public init(at: Date, closing: Set<NeedID>) {
        self.at = at
        self.closing = closing
    }
}
