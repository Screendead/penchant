import Foundation
import Store

/// What the journal shows, labelled so it is never read as a finding (`insights-and-models.md` 4a). No Dart oracle;
/// this build has the kinds an entry alone answers. It carries no p-value and is never phrased as a cause.
public struct Description: Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case busiestWeekday(Int)
        case busiestHour(Int)
        case triggerShare(String)
        /// The habit's average a day on days with a training session done, and on days without.
        case sessionDays
        /// The same on days with an hour or more of the calendar busy from 17:00, and on other days.
        case busyEvenings
    }

    public static let label = "Description, not a finding"
    public static let why = "This is what your journal shows. It has not been tested, so it may be chance."
    /// The days looked back over, and the floors: days of the habit in them, and entries in the named slice.
    public static let lookbackDays = 90
    public static let minimumDays = 14
    public static let minimumSliceEntries = 10

    public let habitID: String
    public let kind: Kind
    /// Entries in the slice named, and in all the habit's entries over the lookback.
    public let sliceEntries: Int
    public let entries: Int
    public let text: String

    /// Busy minutes from 17:00 that make a busy evening.
    public static let busyEveningMinutes = 60

    static let weekdays = ["Mondays", "Tuesdays", "Wednesdays", "Thursdays", "Fridays", "Saturdays", "Sundays"]
}

extension JournalDays {
    /// The habit's descriptions over the 90 days to `today`, empty under the floors.
    public func descriptions(_ habit: String, today: DayKey) -> [Description] {
        let from = today.adding(days: 1 - Description.lookbackDays)
        let recent = uses.filter { use in
            guard use.habitID == habit, use.measure > 0 else { return false }
            let day = dayModel.day(containing: use.at)
            return day >= from && day <= today
        }
        let days = Set(recent.map { dayModel.day(containing: $0.at) })
        guard days.count >= Description.minimumDays else { return [] }
        let n = recent.count
        func make(_ kind: Description.Kind, _ slice: Int, _ text: String) -> Description? {
            slice >= Description.minimumSliceEntries
                ? Description(habitID: habit, kind: kind, sliceEntries: slice, entries: n, text: text) : nil
        }
        var out: [Description] = []

        var byWeekday = [Int](repeating: 0, count: 7)
        var byHour = [Int](repeating: 0, count: 24)
        for use in recent {
            byWeekday[dayModel.day(containing: use.at).weekdayIndex] += 1
            byHour[dayModel.clockMinutes(of: use.at) / 60] += 1
        }
        let w = byWeekday.indices.max { byWeekday[$0] < byWeekday[$1] || (byWeekday[$0] == byWeekday[$1] && $0 > $1) }!
        out += [make(.busiestWeekday(w), byWeekday[w],
                     "Most entries fall on \(Description.weekdays[w]): \(byWeekday[w]) of \(n) in the last 90 days.")]
            .compactMap { $0 }
        let h = byHour.indices.max { byHour[$0] < byHour[$1] || (byHour[$0] == byHour[$1] && $0 > $1) }!
        let hour = h < 10 ? "0\(h):00" : "\(h):00"
        out += [make(.busiestHour(h), byHour[h],
                     "Most entries fall in the hour from \(hour): \(byHour[h]) of \(n) in the last 90 days.")]
            .compactMap { $0 }

        var tagged: [(String, Int)] = []
        for use in recent {
            for path in Set(use.triggers) where !TriggerTree.isFreeText(path) {
                if let i = tagged.firstIndex(where: { $0.0 == path }) { tagged[i].1 += 1 } else { tagged.append((path, 1)) }
            }
        }
        for (path, count) in tagged.sorted(by: { $0.1 != $1.1 ? $0.1 > $1.1 : utf16Less($0.0, $1.0) }) {
            let percent = Int((Double(count) / Double(n) * 100).rounded())
            let label = TriggerTree.labels(path)!.last!
            out += [make(.triggerShare(path), count,
                         "\(label) comes with \(percent)% of entries: \(count) of \(n) in the last 90 days.")]
                .compactMap { $0 }
        }
        return out
    }
}

extension InsightsInput {
    /// The whole catalogue for one habit: what an entry alone answers, then the days with and without a session or
    /// a busy evening. A source not connected adds nothing.
    public func descriptions(_ habit: String) -> [Description] {
        guard journal.hasDescriptionFloor(habit, today: today) else { return [] }
        let base = journal.descriptions(habit, today: today)
        let sessionDays = Set(sessions.filter { $0.state != .skipped }.map(\.day))
        var out = base
        if let made = journal.split(habit, today: today, kind: .sessionDays, on: sessionDays.contains, words: { with, without in
            "On days with a session: \(with) a day. Without one: \(without) a day. Last 90 days."
        }) { out.append(made) }
        if let calendar {
            let busy = Set(calendar.filter { $0.eveningBusyMinutes >= Description.busyEveningMinutes }.map(\.day))
            let known = Set(calendar.map(\.day))
            if let made = journal.split(habit, today: today, kind: .busyEvenings, on: busy.contains, among: known.contains,
                                        words: { with, without in
                "On days with an hour or more booked after 17:00: \(with) a day. Other days: \(without) a day."
            }) { out.append(made) }
        }
        return out
    }
}

extension JournalDays {
    func hasDescriptionFloor(_ habit: String, today: DayKey) -> Bool {
        let from = today.adding(days: 1 - Description.lookbackDays)
        let days = Set(uses.filter { $0.habitID == habit && $0.measure > 0 }.map { dayModel.day(containing: $0.at) })
        return days.filter { $0 >= from && $0 <= today }.count >= Description.minimumDays
    }

    /// The habit's average a day on the days `on` picks against the rest, over the lookback days since the habit
    /// began and `among` knows; nil unless each side has the slice floor of days.
    func split(
        _ habit: String, today: DayKey, kind: Description.Kind, on: (DayKey) -> Bool,
        among: (DayKey) -> Bool = { _ in true }, words: (String, String) -> String
    ) -> Description? {
        guard let start = startDay(of: habit) else { return nil }
        let from = max(start, today.adding(days: 1 - Description.lookbackDays))
        guard from <= today else { return nil }
        var with: [Double] = []
        var without: [Double] = []
        var day = from
        while day <= today {
            if among(day) {
                let total = total(habit, from: day, through: day)
                if on(day) { with.append(total) } else { without.append(total) }
            }
            day = day.adding(days: 1)
        }
        let floor = Description.minimumSliceEntries
        guard with.count >= floor, without.count >= floor else { return nil }
        let a: Double = with.reduce(0, +) / Double(with.count)
        let b: Double = without.reduce(0, +) / Double(without.count)
        let text = words(Comparison.number(a), Comparison.number(b))
        return Description(habitID: habit, kind: kind, sliceEntries: with.count, entries: with.count + without.count, text: text)
    }
}
