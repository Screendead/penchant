import Engine
import Kit
import Store
import SwiftUI

/// Under History's chart: what else the journal holds, each as a small picture that opens it.
struct HistoryTiles: View {
    /// Nil while the range loads and with nothing to chart.
    let drawing: TrendsDrawing?
    let subject: ChartSpec.Series?
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(PatternsModel.self) private var patterns
    @Environment(\.look) private var look

    var body: some View {
        VStack(spacing: Space.xs) {
            if let drawing {
                TilePair {
                    PlaceTile("When it happens", says: hourWords(drawing.hours), action: { navigator.open(.trendsWhen) }) {
                        HourStrip(values: drawing.hours, ink: ink, height: SmallDrawing.height - Space.m)
                    }
                    PlaceTile(
                        "What set it off", says: drawing.triggers.areas.isEmpty ? "Nothing tagged" : nil,
                        spoken: drawing.triggers.areas.map { "\($0.label) \($0.entries)" }.joined(separator: ", "),
                        action: { navigator.open(.trendsTriggers) }
                    ) {
                        TriggerBars(breakdown: drawing.triggers, ink: ink)
                    }
                }
            }
            TilePair {
                PatternsTile()
                MoodTile()
            }
            TilePair {
                PlaceTile("Look back", says: "Last 8 weeks", action: { navigator.open(.lookBack) }) { WeeksGrid(weeks: 8) }
                NoteTile()
            }
        }
        // The kept report, so the Patterns tile has something to draw before that page is ever opened.
        .task { await patterns.refresh(journal) }
    }

    private var ink: Color? {
        let id = subject?.kind == .habit ? subject?.id : journal.activeHabits.first { $0.category.rawValue == subject?.id }?.id
        return id.map { look.habitInk(slot: journal.slot(of: $0)) }
    }

    /// "Mostly from 20:00".
    private func hourWords(_ hours: [Double]) -> String? {
        guard let top = hours.indices.max(by: { hours[$0] < hours[$1] }), hours[top] > 0 else { return nil }
        return String(format: "Mostly from %02d:00", top)
    }
}

/// The three most tagged areas as bars.
struct TriggerBars: View {
    let breakdown: TriggerBreakdown
    var ink: Color?

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs - 2) {
            ForEach(breakdown.areas.prefix(3), id: \.self) { area in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(area.label).type(TypeScale.bodyS).lineLimit(1)
                        Spacer(minLength: Space.xxs)
                        Text("\(area.entries)").type(TypeScale.monoS, .muted)
                    }
                    ShareBar(share: Double(area.entries) / Double(max(breakdown.areas.first?.entries ?? 1, 1)), ink: ink, height: 5)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// The strongest pattern as its strip, or how many there are.
private struct PatternsTile: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(PatternsModel.self) private var patterns
    @Environment(\.look) private var look

    var body: some View {
        let shown = PatternCards.standing(patterns.report, habits: journal.activeHabits)
        let strip = shown.first { if case .strip(let n)? = $0.drawn { n.count == 7 } else { false } } ?? shown.first
        PlaceTile(
            "Patterns", says: strip.map { PatternWords.short($0, journal: journal) } ?? "None yet",
            action: { navigator.open(.patterns(habitID: nil)) }
        ) {
            if let strip {
                PatternDrawing(description: strip, height: SmallDrawing.height - Space.m, small: true)
            }
        }
    }
}

/// The last fourteen days' moods, unpleasant to pleasant, a day a cell.
private struct MoodTile: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look

    var body: some View {
        WhileShown { read() } content: { tile($0.days, last: $0.last) }
    }

    private func read() -> (days: [DayKey: Double], last: String?) {
        let records = journal.records[.moods] ?? []
        return (
            Dictionary(journal.moodDays(records).map { ($0.day, $0.value) }, uniquingKeysWith: { a, _ in a }),
            journal.moodPoints(records).last.map { "\($0.name.capitalizedFirst), \(journal.nearDayWords($0.day))" })
    }

    private func tile(_ days: [DayKey: Double], last: String?) -> some View {
        PlaceTile("Mood", says: last ?? "None logged", action: { navigator.open(.moodHistory) }) {
            VStack(spacing: Space.xxs) {
                ForEach(0..<2, id: \.self) { row in
                    HStack(spacing: Space.xxs) {
                        ForEach(0..<7, id: \.self) { column in
                            let day = journal.today.adding(days: row * 7 + column - 13)
                            RoundedRectangle(cornerRadius: look.corner(Space.xxs))
                                .fill(days[day].map { look.palette.mood.scale(MoodPalette.step($0)).fill.color } ?? look.palette.line.color)
                                .frame(height: (SmallDrawing.height - Space.xxs) / 2)
                        }
                    }
                }
            }
        }
    }
}

/// Whole weeks as rows of days, this one last, darker the more was logged.
struct WeeksGrid: View {
    let weeks: Int
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    var body: some View {
        WhileShown { counts() } content: { grid($0) }
    }

    private func counts() -> [Int] {
        let first = journal.today.monday.adding(days: 7 * (1 - weeks))
        return (0..<weeks * 7).map { journal.derived.index.value.byDay[first.adding(days: $0)]?.count ?? 0 }
    }

    private func grid(_ counts: [Int]) -> some View {
        let top = Double(max(counts.max() ?? 0, 1))
        let none = look.palette.line.color, full = look.palette.text.color, corner = look.corner(2)
        return Canvas { context, box in
            let across = (box.width + Space.xxs) / CGFloat(weeks), down = (box.height + 2) / 7
            for (i, n) in counts.enumerated() {
                let square = CGRect(x: CGFloat(i / 7) * across, y: CGFloat(i % 7) * down, width: across - Space.xxs, height: down - 2)
                context.fill(
                    Path(roundedRect: square, cornerRadius: corner),
                    with: .color(n == 0 ? none : full.opacity(0.25 + 0.75 * Double(n) / top)))
            }
        }
        .frame(height: SmallDrawing.height + Space.s)
        .accessibilityHidden(true)
    }
}

/// The newest thing written, in its own words; opens the Journal.
private struct NoteTile: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        WhileShown { latest } content: { tile($0) }
    }

    private func tile(_ note: (day: DayKey, text: String)?) -> some View {
        PlaceTile("Journal", says: note.map { journal.nearDayWords($0.day) } ?? "Nothing written", spoken: note?.text, action: { navigator.open(.journal) }) {
            if let note {
                Text("\u{201C}\(note.text)\u{201D}").type(TypeScale.body).lineLimit(3).multilineTextAlignment(.leading)
            }
        }
    }

    private var latest: (day: DayKey, text: String)? {
        let entry = journal.entries.last { !($0.content.note ?? "").isEmpty }
            .map { (day: journal.days.day(containing: $0.createdAt.date), text: $0.content.note ?? "") }
        let day = journal.dayNotes.filter { !$0.text.isEmpty }.max { $0.day < $1.day }
            .flatMap { note in DayKey(parsing: note.day).map { (day: $0, text: note.text) } }
        guard let entry, let day else { return entry ?? day }
        return entry.day > day.day ? entry : day
    }
}
