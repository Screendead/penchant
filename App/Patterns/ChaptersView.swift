import Engine
import Kit
import Store
import SwiftUI

/// Steady stretches, newest first, each with what moved most and the dates marked inside it. No cause and no p-value.
/// With `habitID`, each stretch says only that habit's level.
struct ChaptersView: View {
    /// Oldest first, as the engine finds them.
    let chapters: [Chapter]
    var habitID: String? = nil
    var markers: [DateMarker] = []
    @Environment(JournalModel.self) private var journal

    static let linesPerChapter = 3

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xl) {
            ForEach(chapters.indices.reversed(), id: \.self) { c in
                let chapter = chapters[c]
                let current = c == chapters.count - 1
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text(ChapterWords.span(chapter, current: current, journal: journal)).type(TypeScale.rowTitle)
                    if c > 0 {
                        Text(ChapterWords.boundary(chapter, journal: journal)).type(TypeScale.body, .muted)
                    }
                    ForEach(lines(c), id: \.self) { Text($0).type(TypeScale.bodyL) }
                    ForEach(inside(chapter, current: current)) { marker in
                        Label {
                            Text("\(marker.name), \(ChapterWords.date(marker.dayKey!, journal: journal))")
                        } icon: {
                            Image(systemName: "flag").accessibilityHidden(true)
                        }
                        .type(TypeScale.body, .muted)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func lines(_ c: Int) -> [String] {
        let levels = chapters[c].levels.filter { habitID == nil || $0.series == habitID }
        return levels.prefix(Self.linesPerChapter).compactMap { level in
            let before = c == 0 ? nil : chapters[c - 1].levels.first { $0.series == level.series }?.value
            return ChapterWords.line(level, before: before, journal: journal)
        }
    }

    private func inside(_ chapter: Chapter, current: Bool) -> [DateMarker] {
        markers.filter { m in
            guard let day = m.dayKey else { return false }
            return day >= chapter.start && (current || day <= chapter.end)
        }
    }
}

enum ChapterWords {
    /// "12 Aug", or "12 Aug 2025" outside this year.
    @MainActor static func date(_ day: DayKey, journal: JournalModel) -> String {
        var style = Date.FormatStyle(locale: journal.locale, timeZone: journal.timeZone).day().month(.abbreviated)
        if day.year != journal.today.year { style = style.year() }
        style.calendar = Calendar(identifier: .gregorian)
        return journal.days.start(of: day).addingTimeInterval(12 * 3600).formatted(style)
    }

    /// "3 Mar to 11 Aug", "12 Aug to now".
    @MainActor static func span(_ chapter: Chapter, current: Bool, journal: JournalModel) -> String {
        "\(date(chapter.start, journal: journal)) to \(current ? "now" : date(chapter.end, journal: journal))"
    }

    /// "Changed around 12 Aug, give or take a week", or "Maybe changed" when the resamples mostly disagree.
    @MainActor static func boundary(_ chapter: Chapter, journal: JournalModel) -> String {
        let weeks = chapter.giveOrTakeWeeks
        let give = weeks <= 1 ? "a week" : "\(weeks) weeks"
        return "\(chapter.sure ? "Changed" : "Maybe changed") around \(date(chapter.start, journal: journal)), give or take \(give)"
    }

    /// "Wine 1.3 a day (down from 2.1)", "Training sessions 3 a week", "Weight 2.1 kg lower".
    @MainActor static func line(_ level: Chapter.Level, before: Double?, journal: JournalModel) -> String? {
        if level.series == Chapters.weight {
            guard let before else { return "Weight \(kg(level.value))" }
            let change = level.value - before
            if kg(abs(change)) == kg(0) { return "Weight about the same" }
            return "Weight \(kg(abs(change))) \(change < 0 ? "lower" : "higher")"
        }
        let name: String
        let per: String
        if level.series == Chapters.sessions {
            name = "Training sessions"
            per = "a week"
        } else {
            guard let habit = journal.habit(level.series) else { return nil }
            name = habit.name
            per = "a day"
        }
        let none = Comparison.number(0)
        let amount = Comparison.number(level.value)
        let now = amount == none ? "No \(name.lowercased())" : "\(name) \(amount) \(per)"
        guard let before else { return now }
        let was = Comparison.number(before)
        if was == amount { return "\(now) (about the same)" }
        if was == none { return "\(now) (up from none)" }
        return "\(now) (\(level.value > before ? "up" : "down") from \(was))"
    }

    private static func kg(_ value: Double) -> String { String(format: "%.1f kg", value) }
}

enum ChaptersRenders {
    /// For `RenderCatalog`'s M6 line. Patterns' own page reruns the engine on its 57-day window, which holds no
    /// chapter, so these draw its "What changed and when" over a model already holding them.
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("patterns-chapters", seed: .longHistory) { journal in
                ChaptersPage(habitID: nil).environment(seeded(journal))
            },
            RenderCase("patterns-chapters-habit", seed: .longHistory) { journal in
                ChaptersPage(habitID: journal.activeHabits.first?.id).environment(seeded(journal))
            },
            RenderCase("mark-date-when") { _ in MarkDateFlow(page: 1, name: "New job") },
        ]
    }

    @MainActor static func seeded(_ journal: JournalModel) -> PatternsModel {
        let today = journal.today
        let markers = [
            DateMarker(id: "m1", day: today.adding(days: -45), name: "New job"),
            DateMarker(id: "m2", day: today.adding(days: -150), name: "Moved house"),
        ]
        return PatternsModel(report: InsightsReport(asOf: today, changes: chapters(journal)), markers: markers)
    }

    /// Thirty-six weeks of the seeded habits with a change twenty weeks in and one eight weeks ago, through the
    /// engine. The journal's window is shorter than a chapter, so the stretches are built here, not by `refresh`.
    @MainActor static func chapters(_ journal: JournalModel) -> [Chapter] {
        let thisWeek = journal.today.monday
        let first = thisWeek.adding(days: -7 * 36)
        let habits = journal.activeHabits.prefix(2).map(\.id)
        var uses: [HabitUse] = []
        var sessions: [SessionMoment] = []
        for n in 0..<(36 * 7) {
            let day = first.adding(days: n)
            let at = journal.days.start(of: day).addingTimeInterval(19 * 3600)
            let wobble = Double((n * 7) % 3)
            if let a = habits.first { uses.append(HabitUse(habitID: a, at: at, measure: (n < 16 * 7 ? 3 : 2) + wobble)) }
            if habits.count > 1 { uses.append(HabitUse(habitID: habits[1], at: at, measure: n < 28 * 7 ? 2 + wobble / 2 : 1)) }
            if n >= 16 * 7, day.weekdayIndex == 1 || day.weekdayIndex == 4 { sessions.append(SessionMoment(day: day, state: .done)) }
        }
        let days = JournalDays(
            dayModel: journal.days, habits: journal.habits.map(HabitInfo.init(habit:)), uses: uses)
        return Chapters.find(InsightsInput(today: journal.today, journal: days, sessions: sessions))
    }
}

/// Patterns' heading and its "What changed and when", for the renders.
private struct ChaptersPage: View {
    let habitID: String?
    @Environment(JournalModel.self) private var journal

    var body: some View {
        Page("History", back: {}) {
            Text(habitID.flatMap { journal.habit($0)?.name } ?? "Patterns").type(TypeScale.displayXL)
            PatternsHeading("What changed and when")
            MarkedDates(habitID: habitID)
        }
    }
}
