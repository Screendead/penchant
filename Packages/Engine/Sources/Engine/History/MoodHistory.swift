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

    /// Nil with no logs in the last `days`. The leading feeling is the one logged most often, a tie going to the one
    /// logged last; a subject or part of the day is "mostly" only when it holds more than half of that feeling's logs.
    public static func make(_ points: [MoodPoint], today: DayKey, dayModel: DayModel) -> MoodSummary? {
        let from = today.adding(days: -(days - 1))
        let recent = points.filter { $0.day >= from && $0.day <= today }
        guard !recent.isEmpty else { return nil }
        let byName = Dictionary(grouping: recent, by: \.name)
        let (name, logs) = byName.max { a, b in
            if a.value.count != b.value.count { return a.value.count < b.value.count }
            let lastA = a.value.map(\.at).max()!, lastB = b.value.map(\.at).max()!
            if lastA != lastB { return lastA < lastB }
            return a.key > b.key
        }!
        let about = mostly(logs.flatMap { Array(Set($0.about)) }, of: logs.count)
        let partOfDay = mostly(logs.map { part(of: dayModel.clockMinutes(of: $0.at)) }, of: logs.count)
        var sentence = "Last 2 weeks: \(name) \(logs.count == 1 ? "once" : "\(logs.count) times")"
        if let about { sentence += ", mostly about \(about)" }
        if let partOfDay { sentence += ", mostly \(partOfDay)" }
        return MoodSummary(name: name, times: logs.count, about: about, partOfDay: partOfDay, sentence: sentence)
    }

    /// The value held by more than half of `count` logs; none for a single log, where "mostly" would mislead.
    private static func mostly(_ values: [String], of count: Int) -> String? {
        guard count > 1 else { return nil }
        let counts = Dictionary(grouping: values, by: { $0 }).mapValues(\.count)
        return counts.filter { $0.value * 2 > count }.max { $0.value < $1.value || ($0.value == $1.value && $0.key > $1.key) }?.key
    }

    /// Mornings 05:00 to 12:00, afternoons to 17:00, evenings to 22:00, nights the rest.
    static func part(of minutes: Int) -> String {
        switch minutes {
        case 300..<720: "mornings"
        case 720..<1020: "afternoons"
        case 1020..<1320: "evenings"
        default: "nights"
        }
    }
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
