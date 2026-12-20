import Foundation
import Store

/// One mood log reduced for History: where it sits on the map, and the words to name it by. The app fills these
/// from the mood vocabulary, so the engine never reads a vocabulary id.
public struct MoodPoint: Hashable, Sendable, Identifiable {
    /// The mood record's id.
    public let id: String
    public let day: DayKey
    public let at: Date
    /// -1 (unpleasant) to 1 (pleasant).
    public let pleasantness: Double
    /// -1 (low) to 1 (high).
    public let energy: Double
    /// The vocabulary family's id, for its hue.
    public let family: String
    /// The display name of its word, else its family: "anxious".
    public let name: String
    /// What it was about, as display words: "work".
    public let about: [String]

    public init(
        id: String, day: DayKey, at: Date, pleasantness: Double, energy: Double, family: String, name: String,
        about: [String] = []
    ) {
        self.id = id
        self.day = day
        self.at = at
        self.pleasantness = pleasantness
        self.energy = energy
        self.family = family
        self.name = name
        self.about = about
    }
}

/// Mood history's top line: "Last 2 weeks: anxious 4 times, mostly about work, mostly evenings".
public struct MoodSummary: Hashable, Sendable {
    /// The days it looks back over.
    public static let days = 14

    public let name: String
    public let times: Int
    /// Nil when no one subject leads.
    public let about: String?
    /// "mornings", "afternoons", "evenings", "nights"; nil when no part of the day leads.
    public let partOfDay: String?
    public let sentence: String

    public init(name: String, times: Int, about: String?, partOfDay: String?, sentence: String) {
        self.name = name
        self.times = times
        self.about = about
        self.partOfDay = partOfDay
        self.sentence = sentence
    }

    /// Nil with no logs in the last `days`.
    public static func make(_ points: [MoodPoint], today: DayKey, dayModel: DayModel) -> MoodSummary? { nil }
}

/// One day of the month calendar.
public struct MoodCalendarDay: Hashable, Sendable, Identifiable {
    public let day: DayKey
    /// The day's mean pleasantness; nil with no log, which draws as an empty day, never as neutral.
    public let pleasantness: Double?
    public let logs: Int

    public var id: DayKey { day }

    public init(day: DayKey, pleasantness: Double?, logs: Int) {
        self.day = day
        self.pleasantness = pleasantness
        self.logs = logs
    }
}

public enum MoodCalendar {
    /// Every day of the month holding `day`, in order; days after `today` are left out.
    public static func month(holding day: DayKey, _ points: [MoodPoint], today: DayKey) -> [MoodCalendarDay] {
        let first = DayKey(year: day.year, month: day.month, day: 1)!
        var days: [MoodCalendarDay] = []
        var d = first
        while d.month == first.month, d <= today {
            let logs = points.filter { $0.day == d }
            let mean = logs.isEmpty ? nil : logs.map(\.pleasantness).reduce(0, +) / Double(logs.count)
            days.append(MoodCalendarDay(day: d, pleasantness: mean, logs: logs.count))
            d = d.adding(days: 1)
        }
        return days
    }
}
