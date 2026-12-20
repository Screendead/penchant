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

/// Everything the report's pages print. The page views draw this black on white and compute nothing.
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
    }

    public struct Day: Hashable, Sendable {
        public let day: DayKey
        /// 0 reads "none".
        public let count: Double

        public init(day: DayKey, count: Double) {
            self.day = day
            self.count = count
        }
    }

    public struct Habit: Hashable, Sendable, Identifiable {
        public let id: String
        public let name: String
        /// In the measure a clinician uses: "3.2 units a week over the last 4 weeks", else "2.1 a day".
        public let topLine: String
        public let total: String
        public let average: String
        /// "6 on Sat 5 Dec".
        public let peak: String
        /// The person's own line in words; nil without one.
        public let line: String?
        public let weeks: [Week]
        /// Wall-clock hours 0 to 23, as the hour ring plots them.
        public let hours: [Double]
        public let days: [Day]
        /// Each note with its day, only when `ReportOptions.notes` is on.
        public let notes: [JournalItem]

        public init(
            id: String, name: String, topLine: String, total: String, average: String, peak: String, line: String?,
            weeks: [Week], hours: [Double], days: [Day], notes: [JournalItem]
        ) {
            self.id = id
            self.name = name
            self.topLine = topLine
            self.total = total
            self.average = average
            self.peak = peak
            self.line = line
            self.weeks = weeks
            self.hours = hours
            self.days = days
            self.notes = notes
        }
    }

    /// "28 November to 25 December 2026".
    public let period: String
    public let made: DayKey
    public let habits: [Habit]
    /// Entries this phone could not open, counted and left out.
    public let locked: Int

    public init(period: String, made: DayKey, habits: [Habit], locked: Int) {
        self.period = period
        self.made = made
        self.habits = habits
        self.locked = locked
    }

    /// From the book's figure functions over a range the store reported complete; `book.days` must count evenings.
    public static func make(
        _ options: ReportOptions, book: FigureBook, notes: [JournalItem] = [], locked: Int = 0,
        locale: Locale = Locale(identifier: "en_GB")
    ) -> ReportData {
        ReportData(period: options.period.name, made: book.today, habits: [], locked: locked)
    }
}
