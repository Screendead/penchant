import Foundation
import Store

// What the one engine reads (`insights-and-models.md` section 3; `docs/design/mood/stage-3.md` section 6). Plain
// values the app builds from the opened journal, Health and the calendar, so a replay feeds the engine exactly
// what the phone did. Nothing here is read from Reminders, Places or photos.

/// One mood logged.
public struct MoodMoment: Hashable, Sendable {
    public let at: Date
    /// The words picked, as the person reads them ("tired"); a feeling with no word gives its family's.
    public let words: [String]
    /// Where the log sits on the wheel, each -1 to 1; nil when the log has no place there.
    public let pleasantness: Double?
    public let energy: Double?
    /// The random moment the app drew, for a log asked for after a random check-in about that moment; nil for a
    /// log the person started, one made on an entry, and one about the day overall.
    public let drawnAt: Date?

    public init(at: Date, words: [String], pleasantness: Double? = nil, energy: Double? = nil, drawnAt: Date? = nil) {
        self.at = at
        self.words = words
        self.pleasantness = pleasantness
        self.energy = energy
        self.drawnAt = drawnAt
    }
}

/// One answered random check-in, as the model reads it: the urge's strength at a moment the app drew.
public struct UrgeCheckIn: Hashable, Sendable {
    public let at: Date
    /// The random moment it was drawn for; nil on an answer from before that was kept.
    public let drawnAt: Date?
    /// 0 (no urge) to 5.
    public let strength: Int

    public init(at: Date, drawnAt: Date?, strength: Int) {
        self.at = at
        self.drawnAt = drawnAt
        self.strength = strength
    }
}

/// One day of Apple Health as the model reads it. A measure Health has no value for is nil, never 0.
public struct HealthDay: Hashable, Sendable {
    public let day: DayKey
    /// Last night's sleep (noon to noon), in minutes.
    public let sleepMinutes: Double?
    /// Heart rate variability (SDNN), in milliseconds.
    public let hrv: Double?
    /// Beats a minute.
    public let restingRate: Double?
    public let steps: Double?

    public init(day: DayKey, sleepMinutes: Double? = nil, hrv: Double? = nil, restingRate: Double? = nil, steps: Double? = nil) {
        self.day = day
        self.sleepMinutes = sleepMinutes
        self.hrv = hrv
        self.restingRate = restingRate
        self.steps = steps
    }
}

/// A noted urge.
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
    /// The habit this item is already an entry of: counted there, never twice.
    public let countsAs: String?
    /// The saved foods in it, by name as the person saved them: the meal's kinds.
    public let kinds: [String]
    /// What the item states; a figure it does not state is nil, never 0.
    public let kcal: Double?
    public let caffeineMg: Double?
    public let alcoholG: Double?

    public init(
        at: Date, countsAs: String? = nil, kinds: [String] = [], kcal: Double? = nil, caffeineMg: Double? = nil,
        alcoholG: Double? = nil
    ) {
        self.at = at
        self.countsAs = countsAs
        self.kinds = kinds
        self.kcal = kcal
        self.caffeineMg = caffeineMg
        self.alcoholG = alcoholG
    }
}

public struct SessionMoment: Hashable, Sendable {
    public enum State: String, Hashable, Sendable { case done, partial, skipped }

    public let day: DayKey
    public let state: State
    /// When it was started, else when it was logged; nil when neither is known.
    public let at: Date?
    /// Borg 6 to 20; nil when not given.
    public let effort: Int?

    public init(day: DayKey, state: State, at: Date? = nil, effort: Int? = nil) {
        self.day = day
        self.state = state
        self.at = at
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

public struct InsightsInput: Sendable {
    public var today: DayKey
    public var journal: JournalDays
    /// `dayStates`: per day, the habits marked clean; nil for every habit.
    public var cleanDays: [DayKey: Set<String>?]
    public var moods: [MoodMoment]
    public var meals: [MealMoment]
    public var sessions: [SessionMoment]
    public var weights: [WeightMoment]
    /// Nil while the calendar is not connected, never an empty list.
    public var calendar: [CalendarDay]?
    /// Each habit's name, for the descriptions that name another habit. A habit without one is never named.
    public var habitNames: [String: String]
    /// Inputs to the model only: never a target, never a total.
    public var urges: [UrgeMoment]
    public var checkIns: [UrgeCheckIn]
    /// Nil while Apple Health is not connected, never an empty list.
    public var health: [HealthDay]?
    /// The habits that are themselves alcohol, and those that are caffeine: never set against the same substance
    /// logged with a meal.
    public var alcoholHabits: Set<String>
    public var caffeineHabits: Set<String>

    public init(
        today: DayKey, journal: JournalDays, cleanDays: [DayKey: Set<String>?] = [:], moods: [MoodMoment] = [],
        meals: [MealMoment] = [], sessions: [SessionMoment] = [], weights: [WeightMoment] = [], calendar: [CalendarDay]? = nil,
        habitNames: [String: String] = [:], urges: [UrgeMoment] = [], checkIns: [UrgeCheckIn] = [],
        health: [HealthDay]? = nil, alcoholHabits: Set<String> = [], caffeineHabits: Set<String> = []
    ) {
        self.urges = urges
        self.checkIns = checkIns
        self.health = health
        self.alcoholHabits = alcoholHabits
        self.caffeineHabits = caffeineHabits
        self.today = today
        self.journal = journal
        self.cleanDays = cleanDays
        self.moods = moods
        self.meals = meals
        self.sessions = sessions
        self.weights = weights
        self.calendar = calendar
        self.habitNames = habitNames
    }
}

extension InsightsInput {
    /// The input as it stood `days` earlier: everything after that day gone.
    public func earlier(days back: Int) -> InsightsInput {
        let zone = journal.dayModel
        let day = today.adding(days: -back)
        func keep(_ at: Date) -> Bool { zone.lateDay(of: at) <= day }
        var out = self
        out.today = day
        out.journal = JournalDays(dayModel: zone, habits: journal.habits, uses: journal.uses.filter { zone.day(of: $0) <= day }, counting: journal.counting)
        out.moods = moods.filter { keep($0.at) }
        out.meals = meals.filter { keep($0.at) }
        out.sessions = sessions.filter { $0.day <= day }
        out.weights = weights.filter { keep($0.at) }
        out.urges = urges.filter { keep($0.at) }
        out.checkIns = checkIns.filter { keep($0.at) }
        out.health = health.map { $0.filter { $0.day <= day } }
        out.calendar = calendar.map { $0.filter { $0.day <= day } }
        return out
    }
}
