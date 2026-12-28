import Foundation
import Store

/// What the person chose for a one-page report.
public struct ReportOptions: Hashable, Sendable {
    /// Each rolls back from today; never "this calendar month so far".
    public enum Period: String, CaseIterable, Sendable {
        case fourWeeks, threeMonths, sixMonths, twelveMonths

        /// Whole weeks, so the week table has no short week.
        public var days: Int {
            switch self {
            case .fourWeeks: 28
            case .threeMonths: 91
            case .sixMonths: 182
            case .twelveMonths: 364
            }
        }

        public var name: String {
            switch self {
            case .fourWeeks: "Last 4 weeks"
            case .threeMonths: "Last 3 months"
            case .sixMonths: "Last 6 months"
            case .twelveMonths: "Last 12 months"
            }
        }

        /// The first day read, today being the last.
        public func start(today: DayKey) -> DayKey { today.adding(days: 1 - days) }
    }

    public enum Paper: String, Sendable {
        case a4, letter

        /// Letter where the frozen app uses it (`docs/architecture/design.md`, Report), else A4.
        public init(region: String?) {
            self = Self.letterRegions.contains(region ?? "") ? .letter : .a4
        }

        static let letterRegions: Set<String> = [
            "US", "CA", "MX", "PR", "PH", "CL", "CO", "VE", "GT", "CR", "PA", "DO", "SV", "NI", "HN", "BZ",
        ]

        /// In PDF points.
        public var size: (width: Double, height: Double) { self == .a4 ? (595.28, 841.89) : (612, 792) }
    }

    public var habitIDs: [String]
    public var period: Period
    /// Off unless the person turns it on.
    public var notes: Bool
    public var paper: Paper

    public init(habitIDs: [String], period: Period = .fourWeeks, notes: Bool = false, paper: Paper = .a4) {
        self.habitIDs = habitIDs
        self.period = period
        self.notes = notes
        self.paper = paper
    }
}

/// Everything the report's pages print, already in words. The page views draw this black on white and compute
/// nothing.
public struct ReportData: Hashable, Sendable {
    public struct Week: Hashable, Sendable {
        public let start: DayKey
        public let count: Double
        /// Nil for a habit with no strength.
        public let units: Double?

        public init(start: DayKey, count: Double, units: Double?) {
            self.start = start
            self.count = count
            self.units = units
        }

        /// "23 Nov".
        public var startText: String { ReportWords.shortDay(start) }
        public var countText: String { Comparison.number(count) }
        public var unitsText: String? { units.map(Comparison.number) }
    }

    public struct Day: Hashable, Sendable {
        public let day: DayKey
        /// 0 reads "none".
        public let count: Double
        /// How far the day sits from the mean of the period's days with any, in standard deviations; nil on a day with
        /// none, and 0 while there are too few days to say.
        public let score: Double?

        public init(day: DayKey, count: Double, score: Double? = nil) {
            self.day = day
            self.count = count
            self.score = score
        }

        /// "none", never "0".
        public var text: String { count == 0 ? "none" : Comparison.number(count) }
    }

    /// A tag and the entries it is on.
    public struct Tag: Hashable, Sendable {
        public let label: String
        public let entries: Int
    }

    public static let mostTags = 6
    /// Scores at or past this take the strongest shade.
    public static let fullScore = 2.0
    static let scoreFromDays = 5

    /// One calendar month of the day grid, Monday first, without the weeks the period does not reach.
    public struct Month: Hashable, Sendable {
        /// "December 2026".
        public let name: String
        /// Seven a row; nil is a day outside the period or outside the month.
        public let cells: [Day?]

        public init(name: String, cells: [Day?]) {
            self.name = name
            self.cells = cells
        }
    }

    public struct Note: Hashable, Sendable, Identifiable {
        public let id: String
        /// "Sat 5 Dec, 21:40", with the year when the period crosses one.
        public let when: String
        public let text: String

        public init(id: String, when: String, text: String) {
            self.id = id
            self.when = when
            self.text = text
        }
    }

    public struct Habit: Hashable, Sendable, Identifiable {
        public let id: String
        public let name: String
        /// In the measure a clinician uses: "13.2 units a week over the last 4 weeks", else "2.1 vapes a day over
        /// the last 4 weeks".
        public let topLine: String
        /// "23 glasses".
        public let total: String
        /// "52.6 units"; nil without a strength.
        public let totalUnits: String?
        /// "3 entries have no strength, so they are not in the units"; nil when every entry counts.
        public let unitsLeftOut: String?
        /// "0.8 glasses a day"; a week ("24 vapes a week") where the top line already gives the day.
        public let average: String
        /// "6 glasses, Sat 5 Dec", or "none".
        public let peak: String
        /// "12 of 28".
        public let daysWith: String
        /// "3 glasses a day, over it on 4 of 28 days"; nil without one.
        public let line: String?
        /// The week table's column heads: "glasses" and "units" (nil without a strength).
        public let countHead: String
        public let unitsHead: String?
        public let weeks: [Week]
        /// Wall-clock hours 0 to 23, as the hour ring plots them.
        public let hours: [Double]
        /// "Time of day", or "Time of day, last 90 days" where the profile reads less than the period.
        public let hoursTitle: String
        /// "Busiest 20:00 to 23:00"; nil with nothing logged.
        public let busiest: String?
        public let days: [Day]
        public let months: [Month]
        /// The most common tags, most first; the person's own words only with notes in.
        public let tags: [Tag]
        /// "12 of 40 entries tagged."
        public let tagged: String
        /// Each note with its day, only when `ReportOptions.notes` is on.
        public let notes: [Note]
    }

    /// "23 November to 20 December 2026".
    public let period: String
    public let made: DayKey
    /// "Made 20 December 2026 from entries logged in Penchant."
    public let madeLine: String
    public let habits: [Habit]
    /// Day notes and their follow-up answers, only when `ReportOptions.notes` is on.
    public let dayNotes: [Note]
    public let notesIncluded: Bool
    /// Entries this phone could not open, counted and left out.
    public let locked: Int
    /// "Left out: 3 entries that would not open on this phone."; nil when none were.
    public var lockedLine: String? {
        locked == 0 ? nil : "Left out: \(locked) \(locked == 1 ? "entry" : "entries") that would not open on this phone."
    }

    /// From the book's figure functions over a range the store reported complete; `book.days` must count evenings
    /// and must already lack the locked entries counted in `locked`. `lines` are the habits' own lines, which the
    /// book does not carry; `notes` the journal's items, filtered here to the habits and the period.
    public static func make(
        _ options: ReportOptions, book: FigureBook, lines: [String: HabitLine] = [:], notes: [JournalItem] = [],
        locked: Int = 0, locale: Locale = Locale(identifier: "en_GB")
    ) -> ReportData {
        let today = book.today
        let start = options.period.start(today: today)
        let chosen = book.habits.filter { options.habitIDs.contains($0.id) }
        let inPeriod = notes.filter { $0.day >= start && $0.day <= today && !$0.text.isEmpty }.sorted { $0.at < $1.at }
        func note(_ item: JournalItem) -> Note {
            let minutes = book.days.dayModel.clockMinutes(of: item.at)
            let clock = String(format: "%02d:%02d", minutes / 60, minutes % 60)
            let year = start.year != today.year ? " \(item.day.year)" : ""
            return Note(id: item.id, when: "\(ReportWords.weekdayDay(item.day))\(year), \(clock)", text: item.text)
        }
        let habits = chosen.map { habit in
            Self.habit(
                habit, options: options, book: book, line: lines[habit.id],
                notes: options.notes ? inPeriod.filter { $0.habitID == habit.id && $0.kind == .entryNote }.map(note) : [],
                locale: locale)
        }
        let dayNotes = options.notes ? inPeriod.filter { $0.kind == .dayNote || $0.kind == .followUp }.map(note) : []
        return ReportData(
            period: "\(ReportWords.longDay(start, year: start.year != today.year)) to \(ReportWords.longDay(today, year: true))",
            made: today, madeLine: "Made \(ReportWords.longDay(today, year: true)) from entries logged in Penchant.",
            habits: habits, dayNotes: dayNotes, notesIncluded: options.notes, locked: locked)
    }

    static func habit(
        _ habit: FigureHabit, options: ReportOptions, book: FigureBook, line: HabitLine?, notes: [Note], locale: Locale
    ) -> Habit {
        let n = options.period.days
        let series = ChartSpec.Series(.habit, id: habit.id)
        var unitSeries = series
        unitSeries.measure = .units
        let words = ChartFigures.words([habit], .count)
        let strength = habit.strength
        func amount(_ id: FigureID, _ s: ChartSpec.Series = series) -> Double {
            if case .amount(let x) = book.value(id, s, rangeDays: n, at: .now) { return x }
            return 0
        }
        let daily = book.range(n, [series], bucket: .day)
        let total = amount(.rangeTotal)
        let unitless = strength.map { s in
            book.uses(series).filter { use in
                daily.bucket(of: book.days.dayModel.day(of: use, counting: book.days.counting)) != nil && s.of(use) == nil
            }.count
        } ?? 0
        let unitsTotal = strength == nil ? nil : amount(.unitsTotal)

        let dayTotals = book.figures.bucketTotals(daily, book.uses(series))
        let scores = scores(dayTotals)
        let days = dayTotals.indices.map { Day(day: daily.bucketStart($0), count: dayTotals[$0], score: scores[$0]) }
        let logged = book.uses(series).filter { daily.bucket(of: book.days.dayModel.day(of: $0, counting: book.days.counting)) != nil }
        let (tags, tagged) = tags(logged, ownWords: options.notes)

        let weekly = book.range(n, [series], bucket: .week)
        let weekCounts = book.figures.bucketTotals(weekly, book.uses(series))
        let weekUnits = strength == nil ? nil : book.figures.bucketTotals(weekly, book.uses(unitSeries))
        let weeks = weekCounts.indices.map {
            Week(start: weekly.bucketStart($0), count: weekCounts[$0], units: weekUnits?[$0])
        }

        var peak = "none"
        if case .peakDay(let day, let x) = book.value(.peakDay, series, rangeDays: n, at: .now), x > 0 {
            let start = options.period.start(today: book.today)
            peak = "\(ChartFigures.amount(x, words, locale: locale)), \(ReportWords.weekdayDay(day))"
                + (start.year != book.today.year ? " \(day.year)" : "")
        }
        var hours = [Double](repeating: 0, count: 24)
        var busiest: String?
        if case .hours(let profile) = book.value(.hourProfile, series, rangeDays: n, at: .now) {
            hours = profile.hours
            if profile.total > 0 {
                busiest = "Busiest \(Description.hourWords(profile.busiestStart, "to"))"
            }
        }
        let periodWords = "the " + options.period.name.lowercased()
        let topLine: String
        if let strength, let unitsTotal {
            let perWeek = unitsTotal / Double(n / 7)
            let perDay = unitsTotal / Double(n)
            topLine = strength.unit == .mg
                ? "\(ReportWords.strength(perDay, strength.unit)) a day over \(periodWords)"
                : "\(ReportWords.strength(perWeek, strength.unit)) a week over \(periodWords)"
        } else {
            topLine = "\(ChartFigures.amount(total / Double(n), words, locale: locale)) a day over \(periodWords)"
        }

        let lineWords = line.map { line -> String in
            let mark = "\(ChartFigures.amount(line.amount, words, locale: locale)) a \(line.period.rawValue)"
            switch line.period {
            case .day:
                let over = dayTotals.filter { $0 > line.amount }.count
                return "\(mark), over it on \(over) of \(n) days"
            case .week:
                let over = weekCounts.filter { $0 > line.amount }.count
                return "\(mark), over it in \(over) of \(weekCounts.count) weeks"
            }
        }

        return Habit(
            id: habit.id, name: habit.name, topLine: topLine, total: ChartFigures.amount(total, words, locale: locale),
            totalUnits: strength.flatMap { s in unitsTotal.map { ReportWords.strength($0, s.unit) } },
            unitsLeftOut: unitless == 0
                ? nil : "\(unitless) \(unitless == 1 ? "entry has" : "entries have") no strength, so \(unitless == 1 ? "it is" : "they are") not in the units",
            average: strength == nil
                ? "\(ChartFigures.amount(total / Double(n / 7), words, locale: locale)) a week"
                : "\(ChartFigures.amount(total / Double(n), words, locale: locale)) a day", peak: peak,
            daysWith: "\(dayTotals.filter { $0 > 0 }.count) of \(n)", line: lineWords,
            countHead: words?.other ?? habit.unitLabel,
            unitsHead: strength.map { ReportWords.strengthHead($0.unit) }, weeks: weeks, hours: hours,
            hoursTitle: n > UsageRange.hourProfileMaxDays
                ? "Time of day, last \(UsageRange.hourProfileMaxDays) days" : "Time of day",
            busiest: busiest, days: days, months: months(days), tags: tags,
            tagged: logged.isEmpty ? "Nothing logged." : "\(tagged) of \(logged.count) \(logged.count == 1 ? "entry" : "entries") tagged.", notes: notes)
    }

    /// The older app's `dayScores`.
    static func scores(_ days: [Double]) -> [Double?] {
        let used = days.filter { $0 > 0 }
        let mean = used.isEmpty ? 0 : used.reduce(0, +) / Double(used.count)
        let deviation = used.count < 2 ? 0 : (used.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(used.count - 1)).squareRoot()
        let flat = used.count < scoreFromDays || deviation < 1e-9
        return days.map { $0 > 0 ? (flat ? 0 : ($0 - mean) / deviation) : nil }
    }

    /// The most common tags, and how many entries carry any. The person's own words are notes, and stay out with them.
    static func tags(_ uses: [HabitUse], ownWords: Bool) -> ([Tag], tagged: Int) {
        var counts: [String: Int] = [:]
        var tagged = 0
        for use in uses {
            let mine = Set(use.triggers).filter { ownWords || !TriggerTree.isFreeText($0) }
            if !mine.isEmpty { tagged += 1 }
            for tag in mine { counts[TriggerTree.display(tag), default: 0] += 1 }
        }
        let ranked = counts.sorted { $0.value != $1.value ? $0.value > $1.value : utf16Less($0.key, $1.key) }
        return (ranked.prefix(mostTags).map { Tag(label: $0.key, entries: $0.value) }, tagged)
    }

    /// The calendar months the days touch, each laid out Monday first.
    static func months(_ days: [Day]) -> [Month] {
        guard let first = days.first?.day, let last = days.last?.day else { return [] }
        let byDay = Dictionary(days.map { ($0.day, $0) }, uniquingKeysWith: { a, _ in a })
        var result: [Month] = []
        var monthStart = DayKey(year: first.year, month: first.month, day: 1)!
        while monthStart <= last {
            let next = monthStart.month == 12
                ? DayKey(year: monthStart.year + 1, month: 1, day: 1)! : DayKey(year: monthStart.year, month: monthStart.month + 1, day: 1)!
            let length = monthStart.days(to: next)
            var cells = [Day?](repeating: nil, count: monthStart.weekdayIndex)
            for d in 0..<length { cells.append(byDay[monthStart.adding(days: d)]) }
            while cells.count % 7 != 0 { cells.append(nil) }
            cells = stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<$0 + 7]) }
                .filter { $0.contains { $0 != nil } }.flatMap { $0 }
            result.append(Month(name: "\(ReportWords.months[monthStart.month - 1]) \(monthStart.year)", cells: cells))
            monthStart = monthStart.adding(days: length)
        }
        return result
    }
}

enum ReportWords {
    static let months = [
        "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November",
        "December",
    ]
    static let weekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    /// "23 Nov".
    static func shortDay(_ day: DayKey) -> String { "\(day.day) \(months[day.month - 1].prefix(3))" }
    /// "Sat 5 Dec".
    static func weekdayDay(_ day: DayKey) -> String { "\(weekdays[day.weekdayIndex]) \(shortDay(day))" }
    /// "23 November", with " 2026" when `year`.
    static func longDay(_ day: DayKey, year: Bool) -> String {
        "\(day.day) \(months[day.month - 1])" + (year ? " \(day.year)" : "")
    }

    /// "13.2 units", "1 standard drink", "105 g of alcohol", "190 mg of caffeine".
    static func strength(_ x: Double, _ unit: StrengthUnit) -> String {
        let n = Comparison.number(x)
        switch unit {
        case .ukUnit: return "\(n) \(n == "1" ? "unit" : "units")"
        case .standardDrink: return "\(n) \(n == "1" ? "standard drink" : "standard drinks")"
        case .grams: return "\(n) g of alcohol"
        case .mg: return "\(n) mg of caffeine"
        }
    }

    static func strengthHead(_ unit: StrengthUnit) -> String {
        switch unit {
        case .ukUnit: "units"
        case .standardDrink: "std drinks"
        case .grams: "g alcohol"
        case .mg: "mg caffeine"
        }
    }
}
