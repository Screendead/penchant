import Engine
import Kit
import Store
import SwiftUI

/// History › Look back: each year as its days, the last weeks as small charts, the week's guess and how earlier ones went,
/// letters, marked dates.
struct LookBackScreen: View {
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(PatternsModel.self) private var patterns
    @State private var past: PastDays?

    /// The year in season, else last year, and the one before it while the journal reaches back that far.
    private var years: [Int] {
        let first = Year.inSeason(journal.today) ?? journal.today.year - 1
        let began = journal.habits.map { journal.days.day(containing: $0.createdAt.date).year }.min()
        return began.map { $0 < first } == true ? [first, first - 1] : [first]
    }

    static let weeks = 6

    var body: some View {
        // The weeks are all in what the phone holds; the year is counted only once all of it is read.
        let year = past
        let past = year ?? PastDays(journal.entries, days: journal.days)
        Page("History", back: { navigator.back() }) {
            Text("Look back").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            VStack(spacing: Space.xs) {
                ForEach(years, id: \.self) { number in
                    let logged = year?.daysLogged(number)
                    PlaceTile(
                        "Your \(String(number))", says: logged.map { "\($0) \($0 == 1 ? "day" : "days") logged" } ?? "Reading\u{2026}",
                        action: { navigator.open(.year(number)) }
                    ) {
                        YearGrid(year: number, past: past, today: journal.today)
                    }
                }
            }
            .padding(.top, Space.m)

            if let last = patterns.lastWeekBuilt {
                PatternsHeading("Weeks")
                VStack(spacing: Space.xs) {
                    ForEach(0..<Self.weeks / 2, id: \.self) { row in
                        TilePair {
                            ForEach(0..<2, id: \.self) { column in
                                WeekTile(week: last.adding(days: -7 * (row * 2 + column)), past: past)
                            }
                        }
                    }
                }
                .padding(.top, Space.xs)
            }

            ThisWeeksGuess()
            GuessHistory()

            PatternsHeading("Letters")
            RowCard {
                ForEach(patterns.letters, id: \.id) { letter in
                    LinkRow(LetterWords.title(letter, journal: journal)) { navigator.open(.letter(id: letter.id)) }
                }
            }
            AddButton("Write a letter") { navigator.start(.letterWrite(nil)) }

            PatternsHeading("What changed and when")
            MarkedDates().padding(.top, Space.xs)
        }
        .task { await patterns.refresh(journal) }
        .task(id: journal.wholeRevision) {
            let first = min(DayKey(year: years.min() ?? journal.today.year, month: 1, day: 1)!, journal.today.adding(days: -7 * (Self.weeks + 2)))
            let entries = await journal.entries(from: first)
            let days = journal.days
            self.past = await Task.detached(priority: .userInitiated) { PastDays(entries, days: days) }.value
        }
    }
}

/// What each day held, habit by habit: the entries for a year's grid and the amounts for a week's chart.
struct PastDays: Sendable {
    private(set) var entries: [DayKey: Int] = [:]
    private(set) var amounts: [DayKey: [String: Double]] = [:]

    init(_ all: [Entry], days: DayModel) {
        for entry in all {
            let day = days.day(containing: entry.createdAt.date)
            entries[day, default: 0] += 1
            amounts[day, default: [:]][entry.viceID, default: 0] += HabitUse(entry: entry).measure
        }
    }

    func daysLogged(_ year: Int) -> Int { entries.keys.filter { $0.year == year }.count }

    func week(_ monday: DayKey) -> [String: Double] {
        (0..<7).reduce(into: [:]) { sum, i in
            for (habit, amount) in amounts[monday.adding(days: i)] ?? [:] { sum[habit, default: 0] += amount }
        }
    }
}

/// A year as a square a day, a week a column, darker the more was logged; days to come are left out.
private struct YearGrid: View {
    let year: Int
    let past: PastDays
    let today: DayKey
    @Environment(\.look) private var look

    var body: some View {
        let first = DayKey(year: year, month: 1, day: 1)!
        let start = first.monday
        let end = DayKey(year: year + 1, month: 1, day: 1)!
        let columns = (start.days(to: end) + 6) / 7
        let top = Double(max(past.entries.filter { $0.key.year == year }.values.max() ?? 1, 1))
        let full = look.palette.text.color, none = look.palette.line.color
        Canvas { context, size in
            let pitch = size.width / CGFloat(columns)
            let side = pitch - 1.5
            for n in 0..<columns * 7 {
                let day = start.adding(days: n)
                guard day >= first, day < end, day <= today else { continue }
                let count = Double(past.entries[day] ?? 0)
                let square = CGRect(x: CGFloat(n / 7) * pitch, y: CGFloat(n % 7) * pitch, width: side, height: side)
                context.fill(
                    Path(roundedRect: square, cornerRadius: look.corner(1.5)),
                    with: .color(count == 0 ? none : full.opacity(0.25 + 0.75 * (count / top).squareRoot())))
            }
        }
        .aspectRatio(CGFloat(columns) / 7, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// A finished week: what each day held in the habits' colours, and the habit that moved most since the week before.
private struct WeekTile: View {
    let week: DayKey
    let past: PastDays
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look

    var body: some View {
        PlaceTile(span, says: moved, action: { navigator.start(.week(week)) }) {
            let days = (0..<7).map { past.amounts[week.adding(days: $0)] ?? [:] }
            let top = max(days.map { $0.values.reduce(0, +) }.max() ?? 0, .ulpOfOne)
            HStack(alignment: .bottom, spacing: Space.xxs + 2) {
                ForEach(days.indices, id: \.self) { i in
                    VStack(spacing: 1) {
                        if days[i].isEmpty { Rectangle().fill(look.palette.line.color).frame(height: 2) }
                        ForEach(journal.habits.filter { days[i][$0.id] != nil }, id: \.id) { habit in
                            Rectangle().fill(look.habitFill(slot: journal.slot(of: habit.id)))
                                .frame(height: max(2, SmallDrawing.height * CGFloat((days[i][habit.id] ?? 0) / top) - 1))
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: look.corner(2)))
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: SmallDrawing.height + Space.xxs, alignment: .bottom)
            .padding(.top, Space.xxs)
        }
    }

    private var span: String {
        let end = week.adding(days: 6)
        return week.month == end.month ? "\(week.day) to \(journal.chartDay(end))" : "\(journal.chartDay(week)) to \(journal.chartDay(end))"
    }

    /// "Vape 24, was 31".
    private var moved: String? {
        let now = past.week(week), before = past.week(week.adding(days: -7))
        let most = journal.activeHabits.max { a, b in shift(a.id, now, before) < shift(b.id, now, before) }
        guard let most, now[most.id] != nil || before[most.id] != nil else { return nil }
        let (n, was) = (journal.number(now[most.id] ?? 0), journal.number(before[most.id] ?? 0))
        return n == was ? "\(most.name) \(n)" : "\(most.name) \(n), was \(was)"
    }

    private func shift(_ id: String, _ now: [String: Double], _ before: [String: Double]) -> Double {
        let a = now[id] ?? 0, b = before[id] ?? 0
        return a + b == 0 ? -1 : abs(a - b) / (a + b)
    }
}
