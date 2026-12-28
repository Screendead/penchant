import Engine
import Kit
import SwiftUI

/// What one printed page holds. A habit takes a page, its day grid a second one past three months, and notes run on
/// over as many pages as they need.
enum ReportSheet: Hashable {
    case habit(ReportData.Habit, grid: Bool)
    case grid(ReportData.Habit)
    case notes(title: String, [ReportData.Note])

    /// The page list for `data` on `paper`.
    static func pages(_ data: ReportData, paper: ReportOptions.Paper) -> [ReportSheet] {
        var pages: [ReportSheet] = []
        for habit in data.habits {
            let gridHere = habit.days.count <= ReportOptions.Period.threeMonths.days
            pages.append(.habit(habit, grid: gridHere))
            if !gridHere { pages.append(.grid(habit)) }
        }
        let budget = ReportLayout.noteLines(paper)
        func run(_ title: String, _ notes: [ReportData.Note]) {
            var page: [ReportData.Note] = []
            var used = 0
            for note in notes {
                let lines = ReportLayout.lines(note)
                if !page.isEmpty, used + lines > budget {
                    pages.append(.notes(title: title, page))
                    page = []
                    used = 0
                }
                page.append(note)
                used += lines
            }
            if !page.isEmpty { pages.append(.notes(title: title, page)) }
        }
        for habit in data.habits where !habit.notes.isEmpty { run("Notes on \(habit.name)", habit.notes) }
        run("Day notes", data.dayNotes)
        return pages
    }
}

/// The printed page's measures, in PDF points.
enum ReportLayout {
    static let margin: CGFloat = 36
    static let gap: CGFloat = 18
    static let noteLine: CGFloat = 12
    /// A line of note text at 9 points across the page.
    static let charactersPerLine = 96
    /// A note longer than this is cut, so one note never needs more than a page.
    static let longestNote = 2400

    /// Its heading, each paragraph's wrapped lines, and the gap after it.
    static func lines(_ note: ReportData.Note) -> Int {
        let paragraphs = String(note.text.prefix(longestNote)).split(separator: "\n", omittingEmptySubsequences: false)
        return 2 + paragraphs.reduce(0) { $0 + max(1, ($1.count + charactersPerLine - 1) / charactersPerLine) }
    }

    static func noteLines(_ paper: ReportOptions.Paper) -> Int {
        Int((CGFloat(paper.size.height) - 2 * margin - 90) / noteLine)
    }

    static func font(_ role: FaceRole, _ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        Font.custom(FaceSet.redHat.name(role), fixedSize: size).weight(weight).monospacedDigit()
    }
}

/// One printed page at paper size, black on white whatever the theme or text size; `ImageRenderer` draws the same
/// view into the PDF, and the preview scales it down.
struct ReportPage: View {
    let data: ReportData
    let sheet: ReportSheet
    let number: Int
    let of: Int
    let paper: ReportOptions.Paper

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Penchant report")
                Spacer()
                Text("Page \(number) of \(of)")
            }
            .font(ReportLayout.font(.text, 7.5))
            .foregroundStyle(PrintInk.faint)
            .padding(.bottom, ReportLayout.gap)
            switch sheet {
            case .habit(let habit, let grid): HabitSheet(habit: habit, period: data.period, grid: grid)
            case .grid(let habit): GridSheet(habit: habit, period: data.period)
            case .notes(let title, let notes): NotesSheet(title: title, period: data.period, notes: notes)
            }
            Spacer(minLength: 0)
            if number == 1 { footer }
        }
        .foregroundStyle(PrintInk.ink)
        .padding(ReportLayout.margin)
        .frame(width: CGFloat(paper.size.width), height: CGFloat(paper.size.height), alignment: .topLeading)
        .background(PrintInk.paper)
        .environment(\.colorScheme, .light)
        .environment(\.dynamicTypeSize, .large)
        .environment(\.look, Look())
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(data.madeLine) Days end at 05:00: anything logged after midnight counts to the evening before.")
            Text(data.notesIncluded ? "Notes included." : "Notes left out.")
            if let locked = data.lockedLine { Text(locked) }
        }
        .font(ReportLayout.font(.text, 7.5))
        .foregroundStyle(PrintInk.faint)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct SheetHead: View {
    let title: String
    let period: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(ReportLayout.font(.display, 22, .black))
            Text(period).font(ReportLayout.font(.text, 9)).foregroundStyle(PrintInk.faint)
        }
    }
}

private struct SectionTitle: View {
    let words: String
    init(_ words: String) { self.words = words }

    var body: some View {
        Text(words).font(ReportLayout.font(.text, 9, .bold)).padding(.bottom, 6)
    }
}

private struct HabitSheet: View {
    let habit: ReportData.Habit
    let period: String
    let grid: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: ReportLayout.gap) {
            SheetHead(title: habit.name, period: period)
            Text(habit.topLine).font(ReportLayout.font(.display, 15, .bold))
            stats
            if let left = habit.unitsLeftOut {
                Text(left + ".").font(ReportLayout.font(.text, 8.5)).foregroundStyle(PrintInk.faint).padding(.top, -10)
            }
            if habit.weeks.count <= 13 {
                HStack(alignment: .top, spacing: ReportLayout.gap * 2) {
                    WeekTable(habit: habit, columns: 1).frame(width: 190, alignment: .leading)
                    VStack(alignment: .leading, spacing: ReportLayout.gap) {
                        HourChart(habit: habit)
                        TagTable(habit: habit)
                    }
                }
            } else {
                WeekTable(habit: habit, columns: (habit.weeks.count + 12) / 13)
                HStack(alignment: .top, spacing: ReportLayout.gap * 2) {
                    HourChart(habit: habit)
                    TagTable(habit: habit)
                }
            }
            if grid { DayGrid(habit: habit, perRow: 3, cell: 15) }
        }
    }

    private var stats: some View {
        HStack(alignment: .top, spacing: ReportLayout.gap) {
            Stat(label: "Total", value: habit.total, more: habit.totalUnits)
            Stat(label: "Average", value: habit.average)
            Stat(label: "Busiest day", value: habit.peak)
            Stat(label: "Days with any", value: habit.daysWith)
            if let line = habit.line { Stat(label: "Own line", value: line) }
        }
    }
}

private struct Stat: View {
    let label: String
    let value: String
    var more: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(ReportLayout.font(.text, 7.5)).foregroundStyle(PrintInk.faint)
            Text(value).font(ReportLayout.font(.text, 10.5, .semibold))
            if let more { Text(more).font(ReportLayout.font(.text, 9)) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct WeekTable: View {
    let habit: ReportData.Habit
    let columns: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle("Each week")
            HStack(alignment: .top, spacing: ReportLayout.gap) {
                ForEach(0..<columns, id: \.self) { c in
                    let rows = Array(habit.weeks.dropFirst(c * 13).prefix(13))
                    VStack(alignment: .leading, spacing: 0) {
                        row(columns > 1 ? "Week" : "Week of", habit.countHead, habit.unitsHead, head: true)
                        ForEach(rows, id: \.start) { week in row(week.startText, week.countText, week.unitsText) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func row(_ when: String, _ count: String, _ units: String?, head: Bool = false) -> some View {
        HStack(spacing: 4) {
            Text(when).frame(maxWidth: .infinity, alignment: .leading)
            Text(count).frame(width: columns > 1 ? 30 : 44, alignment: .trailing)
            if habit.unitsHead != nil { Text(units ?? "").frame(width: columns > 1 ? 34 : 50, alignment: .trailing) }
        }
        .font(head ? ReportLayout.font(.text, 7, .semibold) : ReportLayout.font(.mono, 8))
        .foregroundStyle(head ? PrintInk.faint : PrintInk.ink)
        .lineLimit(1)
        .frame(height: 11)
    }
}

private struct HourChart: View {
    let habit: ReportData.Habit
    static let height: CGFloat = 52

    var body: some View {
        let top = max(habit.hours.max() ?? 0, 1)
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(habit.hoursTitle)
            HStack(alignment: .bottom, spacing: 1.5) {
                ForEach(0..<24, id: \.self) { h in
                    Rectangle()
                        .fill(habit.hours[h] > 0 ? PrintInk.ink : PrintInk.faint.opacity(0.35))
                        .frame(height: habit.hours[h] > 0 ? max(1.5, Self.height * habit.hours[h] / top) : 0.5)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: Self.height, alignment: .bottom)
            HStack(spacing: 0) {
                ForEach([0, 6, 12, 18], id: \.self) { h in
                    Text(String(format: "%02d", h)).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .font(ReportLayout.font(.mono, 7))
            .foregroundStyle(PrintInk.faint)
            .padding(.top, 3)
            if let busiest = habit.busiest {
                Text(busiest).font(ReportLayout.font(.text, 8.5)).padding(.top, 6)
            }
        }
    }
}

/// The most common tags, each a bar against the most common of all.
private struct TagTable: View {
    let habit: ReportData.Habit

    var body: some View {
        let most = Double(max(habit.tags.first?.entries ?? 1, 1))
        VStack(alignment: .leading, spacing: 3) {
            SectionTitle("Most common tags")
            Text(habit.tagged).font(ReportLayout.font(.text, 8.5)).padding(.bottom, 2)
            ForEach(habit.tags, id: \.label) { tag in
                HStack(spacing: 6) {
                    Text(tag.label).font(ReportLayout.font(.text, 8.5)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                    Color.clear.frame(width: 70, height: 5)
                        .overlay(alignment: .leading) { Rectangle().fill(PrintInk.faint).frame(width: 70 * Double(tag.entries) / most) }
                    Text("\(tag.entries)").font(ReportLayout.font(.mono, 8)).frame(width: 20, alignment: .trailing)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct GridSheet: View {
    let habit: ReportData.Habit
    let period: String

    var body: some View {
        VStack(alignment: .leading, spacing: ReportLayout.gap) {
            SheetHead(title: habit.name, period: period)
            DayGrid(habit: habit, perRow: habit.months.count > 9 ? 4 : 3, cell: 16)
        }
    }
}

/// Each day's total in its calendar month, shaded by how far it sits from the average of the days with any; a day with none
/// reads "none" in the faint ink.
private struct DayGrid: View {
    let habit: ReportData.Habit
    let perRow: Int
    let cell: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                SectionTitle("Each day")
                Spacer(minLength: 0)
                key(-ReportData.fullScore, "less than usual")
                key(0, "usual")
                key(ReportData.fullScore, "more than usual")
            }
            Grid(alignment: .topLeading, horizontalSpacing: ReportLayout.gap, verticalSpacing: 14) {
                ForEach(0..<(habit.months.count + perRow - 1) / perRow, id: \.self) { r in
                    GridRow {
                        ForEach(0..<perRow, id: \.self) { c in
                            let i = r * perRow + c
                            if i < habit.months.count { month(habit.months[i]) } else { Color.clear.frame(height: 1) }
                        }
                    }
                }
            }
        }
    }

    private func key(_ score: Double, _ words: String) -> some View {
        HStack(spacing: 3) {
            Rectangle().fill(Self.shade(score)).overlay { Rectangle().stroke(PrintInk.faint.opacity(0.5), lineWidth: 0.4) }.frame(width: 9, height: 7)
            Text(words).font(ReportLayout.font(.text, 7)).foregroundStyle(PrintInk.faint)
        }
        .padding(.leading, 4)
    }

    /// White on the average, to green under it and red over it.
    static func shade(_ score: Double) -> Color {
        let t = min(abs(score) / ReportData.fullScore, 1)
        let (r, g, b) = score < 0 ? (0.47, 0.78, 0.5) : (0.94, 0.45, 0.4)
        return Color(red: 1 + (r - 1) * t, green: 1 + (g - 1) * t, blue: 1 + (b - 1) * t)
    }

    private func month(_ month: ReportData.Month) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(month.name).font(ReportLayout.font(.text, 8, .bold)).padding(.bottom, 3)
            HStack(spacing: 0) {
                ForEach(Array(["M", "T", "W", "T", "F", "S", "S"].enumerated()), id: \.offset) { _, d in
                    Text(d).frame(maxWidth: .infinity)
                }
            }
            .font(ReportLayout.font(.text, 6.5))
            .foregroundStyle(PrintInk.faint)
            .frame(height: 10)
            ForEach(0..<month.cells.count / 7, id: \.self) { w in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { d in
                        Group {
                            if let day = month.cells[w * 7 + d] {
                                if day.count == 0 {
                                    Text("none").font(ReportLayout.font(.text, 5.5)).foregroundStyle(PrintInk.faint)
                                } else {
                                    Text(day.text).font(ReportLayout.font(.mono, 8, .semibold))
                                }
                            } else {
                                Color.clear
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: cell)
                        .background { if let score = month.cells[w * 7 + d]?.score { Self.shade(score).padding(0.5) } }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

private struct NotesSheet: View {
    let title: String
    let period: String
    let notes: [ReportData.Note]

    var body: some View {
        VStack(alignment: .leading, spacing: ReportLayout.gap) {
            SheetHead(title: title, period: period)
            VStack(alignment: .leading, spacing: ReportLayout.noteLine) {
                ForEach(notes) { note in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(note.when).font(ReportLayout.font(.text, 7.5, .semibold)).foregroundStyle(PrintInk.faint)
                        Text(note.text.count > ReportLayout.longestNote ? note.text.prefix(ReportLayout.longestNote) + "…" : note.text)
                            .font(ReportLayout.font(.text, 9))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}
