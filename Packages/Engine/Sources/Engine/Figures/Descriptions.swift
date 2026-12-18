import Foundation
import Store

/// What the journal shows, labelled so it is never read as a finding (`insights-and-models.md` 4a). No Dart oracle;
/// this build has the kinds an entry alone answers. It carries no p-value and is never phrased as a cause.
public struct Description: Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case busiestWeekday(Int)
        case busiestHour(Int)
        case triggerShare(String)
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
