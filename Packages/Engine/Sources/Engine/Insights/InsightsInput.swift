import Foundation
import Store

// What the one engine reads (`insights-and-models.md` section 3; `docs/design/mood/stage-3.md` section 6). Plain
// values the app builds from the opened journal, Health and the calendar, so a replay feeds the engine exactly
// what the phone did. Nothing here is read from Reminders, Places or photos.

/// One mood, with how it came to be logged.
public struct MoodMoment: Hashable, Sendable {
    public enum Source: String, Hashable, Sendable {
        /// Answered within 60 minutes of a moment drawn at random.
        case drawn
        /// Any other mood: the wheel, the entry sheet, the coach's ask, or a check-in answered late.
        case selfLogged
    }

    public let at: Date
    /// -1 to 1.
    public let pleasantness: Double
    /// -1 to 1.
    public let energy: Double
    public let source: Source
    /// The drawn moment and the odds it was drawn at; nil for a self-logged mood.
    public let drawnAt: Date?
    public let odds: Double?
    /// The words picked, as the person reads them ("tired"); a feeling with no word gives its family's.
    public let words: [String]

    public init(
        at: Date, pleasantness: Double, energy: Double, source: Source, drawnAt: Date? = nil, odds: Double? = nil,
        words: [String] = []
    ) {
        self.at = at
        self.pleasantness = pleasantness
        self.energy = energy
        self.source = source
        self.drawnAt = drawnAt
        self.odds = odds
        self.words = words
    }
}

/// A random prompt that was shown, answered or not. A withdrawn prompt never reaches here.
public struct PromptMoment: Hashable, Sendable {
    public let at: Date
    public let odds: Double
    public let answered: Bool
    /// The urge answered at a check-in, 0 to 5.
    public let urge: Int?

    public init(at: Date, odds: Double, answered: Bool, urge: Int? = nil) {
        self.at = at
        self.odds = odds
        self.answered = answered
        self.urge = urge
    }
}

/// A noted urge. An input only: never a target and never a total.
public struct UrgeMoment: Hashable, Sendable {
    public enum Outcome: String, Hashable, Sendable { case passed, hadOne, unknown }

    public let habitID: String
    public let at: Date
    public let strength: Int
    public let outcome: Outcome

    public init(habitID: String, at: Date, strength: Int, outcome: Outcome = .unknown) {
        self.habitID = habitID
        self.at = at
        self.strength = strength
        self.outcome = outcome
    }
}

public struct MealMoment: Hashable, Sendable {
    public let at: Date
    public let kcal: Double?
    public let caffeineMg: Double?
    public let alcoholG: Double?
    /// The habit this item is already an entry of: counted there, never twice.
    public let countsAs: String?
    /// The saved foods in it, by name as the person saved them: the meal's kinds.
    public let kinds: [String]
    /// False when no time of day was given; `at` is then the time it was logged, or midday.
    public let timed: Bool

    public init(
        at: Date, kcal: Double? = nil, caffeineMg: Double? = nil, alcoholG: Double? = nil, countsAs: String? = nil,
        kinds: [String] = [], timed: Bool = true
    ) {
        self.at = at
        self.kcal = kcal
        self.caffeineMg = caffeineMg
        self.alcoholG = alcoholG
        self.countsAs = countsAs
        self.kinds = kinds
        self.timed = timed
    }
}

public struct SessionMoment: Hashable, Sendable {
    public enum State: String, Hashable, Sendable { case done, partial, skipped }

    public let day: DayKey
    public let state: State
    /// Borg, 6 to 20; nil when not given.
    public let effort: Double?

    public init(day: DayKey, state: State, effort: Double? = nil) {
        self.day = day
        self.state = state
        self.effort = effort
    }
}

public struct WeightMoment: Hashable, Sendable {
    public let at: Date
    public let kg: Double

    public init(at: Date, kg: Double) {
        self.at = at
        self.kg = kg
    }
}

/// A Health measure reduced to one value a day. Penchant's own samples never arrive here.
public enum HealthMeasure: String, Hashable, Sendable, CaseIterable {
    case sleepAsleep, sleepOnset, sleepEnd, sleepCore, sleepDeep, sleepREM
    case hrv, restingHeartRate, respiratoryRate, stepCount, activeEnergy
    /// State of Mind's pleasantness, the mood node's second route.
    case stateOfMind
}

public struct HealthDay: Hashable, Sendable {
    public let day: DayKey
    public let values: [HealthMeasure: Double]

    public init(day: DayKey, values: [HealthMeasure: Double]) {
        self.day = day
        self.values = values
    }
}

/// A day of the calendar as the engine may know it: times and head counts, never a title or a name.
public struct CalendarDay: Hashable, Sendable {
    public let day: DayKey
    public let busyMinutes: Int
    /// Busy minutes from 17:00.
    public let eveningBusyMinutes: Int
    public let events: Int
    public let people: Int

    public init(day: DayKey, busyMinutes: Int, eveningBusyMinutes: Int, events: Int, people: Int) {
        self.day = day
        self.busyMinutes = busyMinutes
        self.eveningBusyMinutes = eveningBusyMinutes
        self.events = events
        self.people = people
    }
}

/// The ladder step (15, 30, 60, 90, 120 or 180 minutes) the chosen apps passed that day; 0 for none.
public struct ScreenLadderDay: Hashable, Sendable {
    public let day: DayKey
    public let minutes: Int

    public init(day: DayKey, minutes: Int) {
        self.day = day
        self.minutes = minutes
    }
}

/// A source the person can connect. Absent is nil in `InsightsInput`, never an empty list.
public enum InsightSource: String, Hashable, Sendable, CaseIterable { case health, calendar, screenTime }

public struct InsightsInput: Sendable {
    public var today: DayKey
    public var journal: JournalDays
    /// `dayStates`: per day, the habits marked clean; nil for every habit.
    public var cleanDays: [DayKey: Set<String>?]
    public var moods: [MoodMoment]
    public var prompts: [PromptMoment]
    public var urges: [UrgeMoment]
    public var meals: [MealMoment]
    public var sessions: [SessionMoment]
    public var weights: [WeightMoment]
    public var health: [HealthDay]?
    public var calendar: [CalendarDay]?
    public var screen: [ScreenLadderDay]?
    public var markers: [DateMarker]
    /// Days the coach changed the plan: recorded steps, held fixed.
    public var planChanges: [DayKey]
    /// The kept report, for the `isNew` flags.
    public var previous: InsightsReport?
    /// Findings whose card has been shown since they were new: one stays new until it is here.
    public var seen: Set<String>
    /// Each habit's name, for the descriptions that name another habit. A habit without one is never named.
    public var habitNames: [String: String]

    public init(
        today: DayKey, journal: JournalDays, cleanDays: [DayKey: Set<String>?] = [:], moods: [MoodMoment] = [],
        prompts: [PromptMoment] = [], urges: [UrgeMoment] = [], meals: [MealMoment] = [], sessions: [SessionMoment] = [],
        weights: [WeightMoment] = [], health: [HealthDay]? = nil, calendar: [CalendarDay]? = nil,
        screen: [ScreenLadderDay]? = nil, markers: [DateMarker] = [], planChanges: [DayKey] = [],
        previous: InsightsReport? = nil, seen: Set<String> = [], habitNames: [String: String] = [:]
    ) {
        self.today = today
        self.journal = journal
        self.cleanDays = cleanDays
        self.moods = moods
        self.prompts = prompts
        self.urges = urges
        self.meals = meals
        self.sessions = sessions
        self.weights = weights
        self.health = health
        self.calendar = calendar
        self.screen = screen
        self.markers = markers
        self.planChanges = planChanges
        self.previous = previous
        self.seen = seen
        self.habitNames = habitNames
    }

    public func connected(_ source: InsightSource) -> Bool {
        switch source {
        case .health: health != nil
        case .calendar: calendar != nil
        case .screenTime: screen != nil
        }
    }
}
