import Engine
import Kit
import Store
import SwiftUI

/// Where a link to Compare lands: History's chart with what it can be compared with under it.
struct TrendsCompareScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        Page("History", back: { navigator.back() }) {
            if let selection = navigator.trendsSelection(journal) {
                TrendsReading(selection: selection) { TrendsBody(data: $0) }
            }
        }
    }
}

/// History › When it happens: the hour ring and the average week, on the clock, over Trends' range.
struct TrendsWhenScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look

    var body: some View {
        Page("History", back: { navigator.back() }) {
            Text("When it happens").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            if let selection = navigator.trendsSelection(journal) {
                Text(TrendsWords.range(selection.range)).type(TypeScale.label, .muted).padding(.top, Space.xs)
                TrendsReading(selection: selection) { data in
                    CoverageLine(coverage: data.coverage, range: TrendsWords.loading(selection.range)).padding(.top, Space.s)
                    if let drawing = data.drawn {
                        let hours = drawing.hours, week = drawing.weekdays
                        Text("Hours of the day").type(TypeScale.label, .muted).padding(.top, Space.xl)
                        HourRing(values: hours, ink: ink(selection))
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(HistoryTiles.hourWords(hours) ?? "")
                            .vouched(data.coverage)
                            .padding(.top, Space.m)
                        Text("Days of the week").type(TypeScale.label, .muted).padding(.top, Space.xxl)
                        MiniBars(
                            values: week, ink: ink(selection), lit: week.indices.max { week[$0] < week[$1] }.map { [$0] }, height: 120,
                            letters: MiniBars.weekdays
                        )
                        .accessibilityHidden(false)
                        .accessibilityLabel(
                            zip(MealWeekWords.weekdays, week).map { "\($0) \(journal.number($1))" }.joined(separator: ", "))
                        .vouched(data.coverage)
                        .padding(.top, Space.s)
                    }
                }
            }
        }
    }

    private func ink(_ selection: TrendsSelection) -> Color {
        let id = selection.subject.kind == .habit
            ? selection.subject.id : journal.activeHabits.first { $0.category.rawValue == selection.subject.id }?.id
        return id.map { look.habitInk(slot: journal.slot(of: $0)) } ?? look.chartLook.line
    }
}

/// The 24 hours as a ring, 00 at the top as on Today's dial: each hour's share of the busiest hour as a bar out from
/// the ring.
struct HourRing: View {
    let values: [Double]
    let ink: Color
    @Environment(\.look) private var look

    var body: some View {
        let top = max(values.max() ?? 0, .ulpOfOne)
        ZStack {
            Canvas { context, size in
                let centre = CGPoint(x: size.width / 2, y: size.height / 2)
                let outer = min(size.width, size.height) / 2 - 22
                let inner = outer * 0.45
                context.stroke(
                    Path(ellipseIn: CGRect(x: centre.x - inner, y: centre.y - inner, width: inner * 2, height: inner * 2)),
                    with: .color(look.palette.line.color), lineWidth: 1)
                for (hour, value) in values.enumerated() where value > 0 {
                    let from = Angle.degrees(Double(hour) * 15 - 90 + 1.5)
                    let to = Angle.degrees(Double(hour + 1) * 15 - 90 - 1.5)
                    let reach = inner + (outer - inner) * value / top
                    var wedge = Path()
                    wedge.addArc(center: centre, radius: reach, startAngle: from, endAngle: to, clockwise: false)
                    wedge.addArc(center: centre, radius: inner + 2, startAngle: to, endAngle: from, clockwise: true)
                    wedge.closeSubpath()
                    context.fill(wedge, with: .color(ink.opacity(0.35 + 0.65 * value / top)))
                }
            }
            GeometryReader { geo in
                let radius = min(geo.size.width, geo.size.height) / 2 - 8
                ForEach([0, 6, 12, 18], id: \.self) { hour in
                    let angle = Double(hour) * 15 - 90
                    Text(String(format: "%02d", hour)).foregroundStyle(look.chartLook.axisInk).type(look.chartLook.axis)
                        .position(
                            x: geo.size.width / 2 + radius * cos(angle * .pi / 180),
                            y: geo.size.height / 2 + radius * sin(angle * .pi / 180))
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 280)
    }
}

/// History › What set it off: tagged entries by area over Trends' range, counted in entries.
struct TrendsTriggersScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        Page("History", back: { navigator.back() }) {
            Text("What set it off").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            if let selection = navigator.trendsSelection(journal) {
                Text(TrendsWords.range(selection.range)).type(TypeScale.label, .muted).padding(.top, Space.xs)
                TrendsReading(selection: selection) { data in
                    CoverageLine(coverage: data.coverage, range: TrendsWords.loading(selection.range)).padding(.top, Space.s)
                    if let breakdown = data.drawn?.triggers {
                        if breakdown.areas.isEmpty {
                            Text("No tagged entries in \(TrendsWords.loading(selection.range)).").type(TypeScale.bodyL, .muted)
                                .padding(.top, Space.xl)
                        } else {
                            Text("Of \(breakdown.tagged) tagged entries").type(TypeScale.bodyL, .muted).padding(.top, Space.xl)
                            VStack(spacing: Space.l) {
                                ForEach(breakdown.areas, id: \.self) { area in
                                    VStack(alignment: .leading, spacing: Space.xs) {
                                        HStack(alignment: .firstTextBaseline) {
                                            Text(area.label).type(TypeScale.rowTitle)
                                            Spacer(minLength: Space.s)
                                            Text("\(area.entries)").type(TypeScale.monoM, .muted)
                                        }
                                        ShareBar(share: Double(area.entries) / Double(max(breakdown.tagged, 1)), height: Space.s)
                                    }
                                    .accessibilityElement(children: .combine)
                                }
                            }
                            .vouched(data.coverage)
                            .padding(.top, Space.l)
                        }
                    }
                }
            }
        }
    }
}

/// One day opened from a chart: that evening's entries on the dial, every habit's total, the entries of the habit charted
/// and the day's urges, each opening to read or change, with "Open on Today".
/// An entry before 05:00 belongs to the evening before, as it does on the chart.
struct HistoryDayScreen: View {
    let day: DayKey
    let habitID: String?
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @State private var entries: [Entry]?

    var body: some View {
        Page("History", back: { navigator.back() }) {
            Text(journal.dayWords(day)).type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            if let entries {
                let model = journal.days
                DayDial(
                    beads: entries.map { entry in
                        DialBead(
                            id: entry.id, minute: model.clockMinutes(of: entry.createdAt.date), slot: journal.slot(of: entry.viceID),
                            label: label(entry))
                    },
                    diameter: 240,
                    tapped: { hit in
                        switch hit {
                        case .bead(let id): navigator.start(.entryEdit(id: id))
                        case .hour(_, let ids): if let first = ids.first { navigator.start(.entryEdit(id: first)) }
                        case .mark: break
                        }
                    }
                )
                .frame(maxWidth: .infinity)
                .padding(.top, Space.xl)
                WordFlow(spacing: Space.xs) {
                    ForEach(journal.habits.filter { habit in entries.contains { $0.viceID == habit.id } }, id: \.id) { habit in
                        let total = entries.filter { $0.viceID == habit.id }.reduce(0) { $0 + journal.amount(of: $1) }
                        HStack(spacing: Space.xs) {
                            HabitDot(slot: journal.slot(of: habit.id), diameter: 10)
                            Text("\(habit.name) \(journal.amountWords(total, of: habit))").type(TypeScale.label)
                        }
                        .padding(.horizontal, Space.m)
                        .padding(.vertical, Space.xs)
                        .card(.tile)
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.top, Space.l)
                let urges = journal.urges.filter { model.lateDay(of: $0.createdAt.date) == day && (habitID == nil || $0.viceID == habitID) }
                if !urges.isEmpty {
                    RowGroup("Urges") {
                        ForEach(urges, id: \.id) { urge in
                            LinkRow(
                                journal.habit(urge.viceID)?.name ?? "", lead: journal.timeWords(urge.createdAt.date),
                                value: [urge.content.strength.map { "\($0) of 5" }, urge.content.outcome.map(UrgeWords.outcome)].compactMap { $0 }.joined(separator: ", ")
                            ) { navigator.start(.urgeEdit(id: urge.id)) }
                        }
                    }
                }
                let listed = entries.filter { habitID == nil || $0.viceID == habitID }
                VStack(spacing: 0) {
                    if entries.isEmpty {
                        Text("Nothing logged.").type(TypeScale.bodyL, .muted).frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, Space.m)
                    }
                    ForEach(listed, id: \.id) { entry in
                        if let habit = journal.habit(entry.viceID) {
                            LinkRow(
                                habitID == nil ? habit.name : journal.amountWords(journal.amount(of: entry), of: habit),
                                lead: journal.timeWords(entry.createdAt.date),
                                value: habitID == nil ? journal.amountWords(journal.amount(of: entry), of: habit) : nil
                            ) { navigator.start(.entryEdit(id: entry.id)) }
                        }
                    }
                    LinkRow("Open on Today") {
                        journal.day = day
                        navigator.show(.today)
                    }
                }
                .padding(.top, Space.xl)
            }
        }
        .task(id: [day.text, String(journal.wholeRevision)]) {
            let read = await journal.rangeRead(from: day)
            let model = journal.days
            entries = read.history.entries
                .filter { model.lateDay(of: $0.createdAt.date) == day }
                .sorted { $0.createdAt.date < $1.createdAt.date }
        }
    }

    private func label(_ entry: Entry) -> String? {
        guard let habit = journal.habit(entry.viceID) else { return nil }
        return "\(habit.name), \(journal.amountWords(journal.amount(of: entry), of: habit)), \(journal.timeWords(entry.createdAt.date))"
    }
}
