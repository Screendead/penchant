import Foundation
import Store

/// What the journal shows (`insights-and-models.md` 4a): a count or an average, never phrased as a cause.
public struct Description: Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        /// Monday 0, in the week's order.
        case weekdays([Int])
        /// The three hours from this one, past midnight if need be.
        case hours(from: Int)
        case triggerShare(String)
        /// The habit's average a day on days with a training session done, and on days without.
        case sessionDays
        /// The same on days with an hour or more of the calendar busy from 17:00, and on other days.
        case busyEvenings
        /// The share of the habit's days that another habit, by id, was logged on too.
        case withHabit(String)
        /// The habit's average a day on days a mood word was logged, and on other days with a mood logged.
        case moodWord(String)
        /// The share of the habit's days with a meal holding a saved food, by name.
        case mealKind(String)
    }

    /// The most of each kind that names another habit, word or food, per habit.
    public static let mostPerKind = 2

    /// Never in any description: each claims a cause or judges the person.
    public static let banned = ["makes", "leads to", "because", "good", "well done", "only", "too much", "careful"]

    public static let label = "Description, not a finding"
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
    /// The figures behind `text`, for a page to draw; nil when none were kept.
    public let drawn: Drawn?

    public enum Drawn: Hashable, Sendable, Codable {
        /// Entries on each weekday, Monday first, or in each hour from 00:00.
        case strip([Int])
        /// Entries with the tag, of them all.
        case part(Int, of: Int)
        /// Days with the other thing, of the habit's days; then the same of the days without the habit.
        case share(Int, of: Int, otherwise: Int, ofRest: Int)
        /// The habit's average a day on the days named, and on the rest.
        case averages(Double, otherwise: Double)
    }

    public init(habitID: String, kind: Kind, sliceEntries: Int, entries: Int, text: String, drawn: Drawn? = nil) {
        self.habitID = habitID
        self.kind = kind
        self.sliceEntries = sliceEntries
        self.entries = entries
        self.text = text
        self.drawn = drawn
    }

    /// The bars of a strip that the words name.
    public var named: Set<Int> {
        switch kind {
        case .weekdays(let days): Set(days)
        case .hours(let from): Self.hours(from: from)
        default: []
        }
    }

    public static func hours(from: Int) -> Set<Int> { Set((0..<3).map { (from + $0) % 24 }) }

    /// Whether the slice is large enough to draw. A description that claims a difference is past chance already
    /// (`InsightsInput.descriptions`).
    public var stands: Bool {
        switch drawn {
        case .strip(let counts): counts.count == 7 || sliceEntries * 2 >= entries
        case .share(let n, let of, let m, let rest):
            rest >= Self.minimumRest && abs(Double(n) / Double(max(of, 1)) - Double(m) / Double(rest)) >= 0.15
        case .averages(let a, let b):
            abs(a - b) >= 0.15 * max(a, b) && max(a, b) > 0
        case .part(let n, let of): n * 5 >= of
        case nil: false
        }
    }

    /// Days without the habit that a share needs beside it before the two can be set against each other.
    static let minimumRest = 7

    /// Busy minutes from 17:00 that make a busy evening.
    public static let busyEveningMinutes = 60

    static let weekdays = ["Mondays", "Tuesdays", "Wednesdays", "Thursdays", "Fridays", "Saturdays", "Sundays"]

    /// "Fridays"; "Fridays and Saturdays"; "Fridays, Saturdays and Sundays".
    public static func weekdayWords(_ days: [Int]) -> String {
        let names = days.map { weekdays[$0] }
        return names.count < 2 ? names.joined() : names.dropLast().joined(separator: ", ") + " and " + names.last!
    }

    /// "20:00 and 23:00", the ends of the three hours from `h`.
    public static func hourWords(_ h: Int, _ joined: String = "and") -> String {
        String(format: "%02d:00 \(joined) %02d:00", h, (h + 3) % 24)
    }

    static func days(from: DayKey, through last: DayKey) -> [DayKey] {
        from <= last ? (0...from.days(to: last)).map { from.adding(days: $0) } : []
    }
}

/// A description, and how often chance makes one as strong; nil for a plain count, which claims no difference.
struct LikelyDescription {
    let description: Description
    var chance: Double? = nil
}

extension JournalDays {
    /// The habit's own descriptions over the last `span` days to `today`, empty under the floors. Each names the days it
    /// counted, so a caller holding fewer than `lookbackDays` says how many it holds.
    func descriptions(_ habit: String, today: DayKey, span: Int = Description.lookbackDays) -> [LikelyDescription] {
        let from = today.adding(days: 1 - span)
        let recent = uses.filter { use in
            guard use.habitID == habit, use.measure > 0 else { return false }
            let day = dayModel.day(containing: use.at)
            return day >= from && day <= today
        }
        let days = Set(recent.map { dayModel.day(containing: $0.at) })
        guard days.count >= Description.minimumDays else { return [] }
        let n = recent.count
        func make(
            _ kind: Description.Kind, _ slice: Int, _ text: String, _ drawn: Description.Drawn? = nil, chance: Double? = nil
        ) -> LikelyDescription? {
            guard slice >= Description.minimumSliceEntries else { return nil }
            return LikelyDescription(
                description: Description(habitID: habit, kind: kind, sliceEntries: slice, entries: n, text: text, drawn: drawn),
                chance: chance)
        }
        var out: [LikelyDescription] = []

        var byWeekday = [Int](repeating: 0, count: 7)
        var byHour = [Int](repeating: 0, count: 24)
        for use in recent {
            byWeekday[dayModel.day(containing: use.at).weekdayIndex] += 1
            byHour[dayModel.clockMinutes(of: use.at) / 60] += 1
        }
        let known = Description.days(from: max(from, startDay(of: habit) ?? from), through: today)
        let (named, chance) = ByChance(known, total: { self.total(habit, on: $0) }).weekdays
        // The bars drawn count entries, so days named that are not also the tallest bars would read as a mistake.
        let least = named.map { byWeekday[$0] }.min()!
        let tallest = byWeekday.indices.allSatisfy { named.contains($0) || byWeekday[$0] < least }
        let held = named.reduce(0) { $0 + byWeekday[$1] }
        out += [make(.weekdays(named), held, "\(Description.weekdayWords(named)) hold \(held) of \(n) entries in the last \(span) days.",
                     .strip(byWeekday), chance: tallest ? chance : 1)]
            .compactMap { $0 }
        let h = Figures.busiestStart(byHour.map(Double.init))
        let slice = Description.hours(from: h).reduce(0) { $0 + byHour[$1] }
        out += [make(.hours(from: h), slice,
                     "\(slice) of \(n) entries fall between \(Description.hourWords(h)) in the last \(span) days.", .strip(byHour))]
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
                         "\(label) comes with \(percent)% of entries: \(count) of \(n) in the last \(span) days.", .part(count, of: n))]
                .compactMap { $0 }
        }
        return out
    }
}

extension InsightsInput {
    /// Every habit's descriptions, in the habits' order. Those that claim a difference share one budget for chance, so
    /// looking at more habits, moods and foods does not bring more false ones.
    public func descriptions() -> [Description] {
        let all = journal.habits.filter { !$0.archived }.map { likely($0.id) }
        let cut = ByChance.cut(all.joined().compactMap(\.chance))
        return all.flatMap { habit in Self.most(habit.filter { ($0.chance ?? 0) <= max(cut, 0) }.map(\.description)) }
    }

    /// The whole catalogue for one habit: what an entry alone answers, then the days with and without a session or
    /// a busy evening. A source not connected adds nothing.
    private func likely(_ habit: String) -> [LikelyDescription] {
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
        out += withHabits(habit)
        out += moodWords(habit)
        out += mealKinds(habit)
        return out
    }

    /// The days in the lookback since the habit began, and those with an entry of it.
    private func habitDays(_ habit: String) -> (all: [DayKey], used: [DayKey]) {
        guard let start = journal.startDay(of: habit) else { return ([], []) }
        var all: [DayKey] = []
        var day = max(start, today.adding(days: 1 - Description.lookbackDays))
        while day <= today {
            all.append(day)
            day = day.adding(days: 1)
        }
        return (all, all.filter { journal.total(habit, on: $0) > 0 })
    }

    /// Each other habit with a name, by the share of this habit's days it was logged on, from its own first day.
    private func withHabits(_ habit: String) -> [LikelyDescription] {
        let (all, used) = habitDays(habit)
        let idle = Set(all).subtracting(used)
        var made: [LikelyDescription] = []
        for other in journal.habits where other.id != habit && !other.archived {
            guard let name = habitNames[other.id], !name.isEmpty, let start = journal.startDay(of: other.id) else { continue }
            let days = used.filter { $0 >= start }
            let both = days.filter { journal.total(other.id, on: $0) > 0 }.count
            guard both >= Description.minimumSliceEntries else { continue }
            let text = "On \(both) of the \(days.count) days with an entry, \(name) was logged as well. Last 90 days."
            let rest = idle.filter { $0 >= start }
            let drawn = Description.Drawn.share(
                both, of: days.count, otherwise: rest.filter { journal.total(other.id, on: $0) > 0 }.count, ofRest: rest.count)
            made.append(LikelyDescription(
                description: Description(
                    habitID: habit, kind: .withHabit(other.id), sliceEntries: both, entries: days.count, text: text, drawn: drawn),
                chance: logged(habit, among: all.filter { $0 >= start }).follows { journal.total(other.id, on: $0) > 0 }))
        }
        return made
    }

    /// The habit's average on days each mood word was logged against other days with a mood logged; days with no
    /// mood are not known either way.
    private func moodWords(_ habit: String) -> [LikelyDescription] {
        var byWord: [String: Set<DayKey>] = [:]
        var moodDays = Set<DayKey>()
        for mood in moods {
            let day = journal.dayModel.day(containing: mood.at)
            moodDays.insert(day)
            for word in Set(mood.words) where !word.isEmpty { byWord[word, default: []].insert(day) }
        }
        return byWord.compactMap { word, days in
            journal.split(habit, today: today, kind: .moodWord(word), on: days.contains, among: moodDays.contains) { with, without in
                "On days you logged \(word): \(with) a day. Other days with a mood: \(without) a day. Last 90 days."
            }
        }
    }

    /// Each saved food by the share of the habit's days a meal held it. A food logged as this habit's own entry
    /// is left out, so the habit never comes with itself.
    private func mealKinds(_ habit: String) -> [LikelyDescription] {
        var byKind: [String: (name: String, days: Set<DayKey>)] = [:]
        for meal in meals where meal.countsAs != habit {
            let day = journal.dayModel.day(containing: meal.at)
            for kind in Set(meal.kinds) {
                let key = kind.lowercased()
                guard !key.isEmpty else { continue }
                byKind[key, default: (kind, [])].days.insert(day)
            }
        }
        let (all, used) = habitDays(habit)
        let idle = Set(all).subtracting(used)
        var made: [LikelyDescription] = []
        for (key, kind) in byKind {
            let both = used.filter(kind.days.contains).count
            guard both >= Description.minimumSliceEntries else { continue }
            let text = "On \(both) of the \(used.count) days with an entry, you logged \(kind.name). Last 90 days."
            let drawn = Description.Drawn.share(
                both, of: used.count, otherwise: idle.filter(kind.days.contains).count,
                ofRest: idle.count)
            made.append(LikelyDescription(
                description: Description(
                    habitID: habit, kind: .mealKind(key), sliceEntries: both, entries: used.count, text: text, drawn: drawn),
                chance: logged(habit, among: all).follows(kind.days.contains)))
        }
        return made
    }

    /// Whether the habit was logged at all, day by day.
    private func logged(_ habit: String, among days: [DayKey]) -> ByChance {
        ByChance(days) { journal.total(habit, on: $0) > 0 ? 1 : 0 }
    }

    /// One habit's, with at most `mostPerKind` of each kind that names another habit, word or food: the largest slices
    /// first, ties by text.
    private static func most(_ made: [Description]) -> [Description] {
        func rank(_ kind: Description.Kind) -> Int? {
            switch kind {
            case .withHabit: 0
            case .moodWord: 1
            case .mealKind: 2
            default: nil
            }
        }
        return made.filter { rank($0.kind) == nil }
            + (0..<3).flatMap { k in
                made.filter { rank($0.kind) == k }
                    .sorted { $0.sliceEntries != $1.sliceEntries ? $0.sliceEntries > $1.sliceEntries : utf16Less($0.text, $1.text) }
                    .prefix(Description.mostPerKind)
            }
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
    ) -> LikelyDescription? {
        guard let start = startDay(of: habit) else { return nil }
        let days = Description.days(from: max(start, today.adding(days: 1 - Description.lookbackDays)), through: today).filter(among)
        let with = days.filter(on).map { total(habit, on: $0) }
        let without = days.filter { !on($0) }.map { total(habit, on: $0) }
        let floor = Description.minimumSliceEntries
        guard with.count >= floor, without.count >= floor else { return nil }
        let a: Double = with.reduce(0, +) / Double(with.count)
        let b: Double = without.reduce(0, +) / Double(without.count)
        let text = words(Comparison.number(a), Comparison.number(b))
        return LikelyDescription(
            description: Description(
                habitID: habit, kind: kind, sliceEntries: with.count, entries: with.count + without.count, text: text,
                drawn: .averages(a, otherwise: b)),
            chance: ByChance(days, total: { self.total(habit, on: $0) }).follows(on))
    }
}
