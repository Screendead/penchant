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

    public init(at: Date, words: [String]) {
        self.at = at
        self.words = words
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

    public init(at: Date, countsAs: String? = nil, kinds: [String] = []) {
        self.at = at
        self.countsAs = countsAs
        self.kinds = kinds
    }
}

public struct SessionMoment: Hashable, Sendable {
    public enum State: String, Hashable, Sendable { case done, partial, skipped }

    public let day: DayKey
    public let state: State

    public init(day: DayKey, state: State) {
        self.day = day
        self.state = state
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

    public init(
        today: DayKey, journal: JournalDays, cleanDays: [DayKey: Set<String>?] = [:], moods: [MoodMoment] = [],
        meals: [MealMoment] = [], sessions: [SessionMoment] = [], weights: [WeightMoment] = [], calendar: [CalendarDay]? = nil,
        habitNames: [String: String] = [:]
    ) {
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
