import Engine
import Kit
import Store
import SwiftUI

/// History › Ranges and views: how far back, then the habit, the bars and the measure, each a choice one step in,
/// then rows to the other views of the same selection.
struct TrendsViewsScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @State private var step: Step?

    enum Step { case habit, bucket, measure }

    var body: some View {
        Page("History", back: { if step != nil { step = nil } else { navigator.back() } }) {
            if let selection = navigator.trendsSelection(journal) {
                switch step {
                case nil: main(selection)
                case .habit: habits(selection)
                case .bucket: buckets(selection)
                case .measure: measures(selection)
                }
            }
        }
    }

    @ViewBuilder private func main(_ selection: TrendsSelection) -> some View {
        Text("Ranges and views").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
        VStack(spacing: ChoiceRow.gap) {
            ForEach(TrendsSelection.Range.allCases, id: \.self) { range in
                ChoiceRow(TrendsWords.range(range), selected: selection.range == range) {
                    choose { $0.range = range }
                }
            }
        }
        .padding(.top, RowGroup<EmptyView>.gap)
        VStack(spacing: 0) {
            LinkRow("Habit", value: name(selection.subject)) { step = .habit }
            if selection.view == .line {
                LinkRow("Each bar", value: bucketWords(bucket(selection))) { step = .bucket }
            }
            if measures(for: selection.subject).count > 1 {
                LinkRow("Measure", value: TrendsWords.measure(selection.subject.measure)) { step = .measure }
            }
        }
        .padding(.top, RowGroup<EmptyView>.gap)
        RowGroup {
            if selection.subject.measure == .count {
                LinkRow("Compare") { navigator.open(.trendsCompare) }
            }
            LinkRow("When it happens") { navigator.open(.trendsWhen) }
            LinkRow("What set it off") { navigator.open(.trendsTriggers) }
        }
    }

    @ViewBuilder private func habits(_ selection: TrendsSelection) -> some View {
        Text("Habit").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
        VStack(spacing: ChoiceRow.gap) {
            ForEach(journal.activeHabits, id: \.id) { habit in
                let subject = ChartSpec.Series(.habit, id: habit.id)
                ChoiceRow(habit.name, habitSlot: journal.slot(of: habit.id), selected: selection.subject.id == habit.id && selection.subject.kind == .habit) {
                    pick(subject)
                }
            }
            ForEach(groups, id: \.self) { category in
                ChoiceRow(
                    TrendsWords.group(category), selected: selection.subject.kind == .category && selection.subject.id == category
                ) {
                    pick(ChartSpec.Series(.category, id: category, measure: groupMeasure(category)))
                }
            }
        }
        .padding(.top, RowGroup<EmptyView>.gap)
    }

    @ViewBuilder private func buckets(_ selection: TrendsSelection) -> some View {
        Text("Each bar").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
        VStack(spacing: ChoiceRow.gap) {
            ForEach([ChartSpec.Bucket.day, .week], id: \.self) { bucket in
                ChoiceRow(bucketWords(bucket), selected: self.bucket(selection) == bucket) {
                    choose { $0.bucket = bucket }
                    step = nil
                }
            }
        }
        .padding(.top, RowGroup<EmptyView>.gap)
    }

    @ViewBuilder private func measures(_ selection: TrendsSelection) -> some View {
        Text("Measure").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
        VStack(spacing: ChoiceRow.gap) {
            ForEach(measures(for: selection.subject), id: \.self) { measure in
                ChoiceRow(TrendsWords.measure(measure), selected: selection.subject.measure == measure) {
                    choose { $0.subject.measure = measure }
                    step = nil
                }
            }
        }
        .padding(.top, RowGroup<EmptyView>.gap)
    }

    private func choose(_ change: (inout TrendsSelection) -> Void) {
        guard var next = navigator.trendsSelection(journal) else { return }
        change(&next)
        navigator.trends = next
    }

    private func pick(_ subject: ChartSpec.Series) {
        choose {
            $0.subject = subject
            $0.compared.removeAll { $0 == subject.id }
        }
        step = nil
    }

    /// Categories two or more active habits share; "other" is no group.
    private var groups: [String] {
        let counts = Dictionary(grouping: journal.activeHabits.filter { $0.category != .other }, by: \.category)
        return HabitCategory.allCases.filter { (counts[$0]?.count ?? 0) > 1 }.map(\.rawValue)
    }

    /// Count for a habit; a group adds only in a shared measure, so it has Units and, where priced, Spend.
    private func measures(for subject: ChartSpec.Series) -> [ChartSpec.Series.Measure] {
        let habits = journal.activeHabits.filter {
            subject.kind == .habit ? $0.id == subject.id : $0.category.rawValue == subject.id
        }
        var out: [ChartSpec.Series.Measure] = subject.kind == .habit ? [.count] : []
        if habits.contains(where: { $0.costPerUnit != nil }) { out.append(.spend) }
        if habits.contains(where: { $0.strength != nil }) { out.append(.units) }
        return out
    }

    private func groupMeasure(_ category: String) -> ChartSpec.Series.Measure {
        measures(for: ChartSpec.Series(.category, id: category)).last ?? .units
    }

    private func name(_ subject: ChartSpec.Series) -> String {
        switch subject.kind {
        case .habit: subject.id.flatMap { journal.habit($0)?.name } ?? ""
        case .category: TrendsWords.group(subject.id ?? "")
        case .mood: "Mood"
        case .weight: "Weight"
        }
    }

    /// The bar the chart draws: the chosen one, else a day up to 90 days and a week past it.
    private func bucket(_ selection: TrendsSelection) -> ChartSpec.Bucket {
        selection.bucket ?? ((selection.range.days ?? .max) > 90 ? .week : .day)
    }

    private func bucketWords(_ bucket: ChartSpec.Bucket) -> String { bucket == .day ? "A day" : "A week" }
}

/// History › Compare: up to three other habits, mood or weight, and one Health measure on Trends' chart.
struct TrendsCompareScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.health) private var health
    @State private var access: [TrendsHealth: HealthAccess] = [:]

    var body: some View {
        Page("History", back: { navigator.back() }) {
            Text("Compare").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            if let selection = navigator.trendsSelection(journal) {
                let others = journal.activeHabits.filter { $0.id != selection.subject.id }
                let full = selection.compared.count >= TrendsSelection.maxCompared
                VStack(spacing: ChoiceRow.gap) {
                    ForEach(others, id: \.id) { habit in
                        let on = selection.compared.contains(habit.id)
                        ChoiceRow(habit.name, habitSlot: journal.slot(of: habit.id), selected: on) {
                            choose {
                                if on { $0.compared.removeAll { $0 == habit.id } } else { $0.compared.append(habit.id) }
                            }
                        }
                        .disabled(full && !on)
                    }
                }
                .padding(.top, RowGroup<EmptyView>.gap)
                VStack(spacing: ChoiceRow.gap) {
                    ChoiceRow("Mood", selected: selection.mood) {
                        choose {
                            $0.mood.toggle()
                            if $0.mood { $0.weight = false }
                        }
                    }
                    ChoiceRow("Weight", selected: selection.weight) {
                        choose {
                            $0.weight.toggle()
                            if $0.weight { $0.mood = false }
                        }
                    }
                }
                .padding(.top, Space.xl)
                VStack(spacing: ChoiceRow.gap) {
                    ForEach(TrendsHealth.allCases, id: \.self) { measure in
                        switch access[measure] {
                        case .connected?:
                            ChoiceRow(measure.name, selected: selection.health == measure.rawValue) {
                                choose { $0.health = $0.health == measure.rawValue ? nil : measure.rawValue }
                            }
                        case .notAsked?:
                            LinkRow(measure.name, value: "Connect Health") { Task { await connect(measure) } }
                        case .unavailable?, nil:
                            EmptyView()
                        }
                    }
                }
                .padding(.top, Space.xl)
            }
        }
        .task {
            for measure in TrendsHealth.allCases {
                access[measure] = await health.access(measure.topic, in: journal.healthFiles)
            }
        }
    }

    private func choose(_ change: (inout TrendsSelection) -> Void) {
        guard var next = navigator.trendsSelection(journal) else { return }
        change(&next)
        navigator.trends = next
    }

    private func connect(_ measure: TrendsHealth) async {
        let files = journal.healthFiles
        guard await health.connect(measure.topic, in: files) else { return }
        access[measure] = .connected
        await health.refresh(files)
        choose { $0.health = measure.rawValue }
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
                    if let book = data.book {
                        let hours = ChartFigures(spec(selection, .hours), book: book, locale: journal.locale)
                        let week = ChartFigures(spec(selection, .weekdays), book: book, locale: journal.locale)
                        Text("Hours of the day").type(TypeScale.label, .muted).padding(.top, Space.xl)
                        HourRing(values: hours.series.first?.values ?? [], ink: ink(selection))
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(hours.summary)
                            .accessibilityChartDescriptor(TrendsAudioGraph(figures: hours, labels: []))
                            .vouched(data.coverage)
                            .padding(.top, Space.m)
                        Text("Days of the week").type(TypeScale.label, .muted).padding(.top, RowGroup<EmptyView>.gap)
                        TrendsChart(figures: week, spec: spec(selection, .weekdays)).vouched(data.coverage)
                            .padding(.top, Space.s)
                    }
                }
            }
        }
    }

    /// The subject alone: compared lines belong to the line view.
    private func spec(_ selection: TrendsSelection, _ view: ChartSpec.View) -> ChartSpec {
        ChartSpec(series: [selection.subject], rangeDays: selection.range.days, view: view)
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
                    if let book = data.book {
                        let breakdown = TriggerBreakdown.make(selection, book: book)
                        if breakdown.areas.isEmpty {
                            Text("No tagged entries in \(TrendsWords.loading(selection.range)).").type(TypeScale.bodyL, .muted)
                                .padding(.top, Space.xl)
                        } else {
                            Text("Of \(breakdown.tagged) tagged entries").type(TypeScale.bodyL, .muted).padding(.top, Space.xl)
                            VStack(spacing: 0) {
                                ForEach(breakdown.areas, id: \.self) { area in
                                    LinkRow(area.label, value: "\(area.entries)", chevron: false) {}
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

/// One day opened from a chart: that evening's entries on the dial and as rows, read-only, with "Open on Today".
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
                    diameter: 240
                )
                .frame(maxWidth: .infinity)
                .padding(.top, Space.xl)
                VStack(spacing: 0) {
                    if entries.isEmpty {
                        Text("Nothing logged.").type(TypeScale.bodyL, .muted).frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, Space.m)
                    }
                    ForEach(entries, id: \.id) { entry in
                        if let habit = journal.habit(entry.viceID) {
                            LinkRow(
                                habitID == nil ? habit.name : journal.amountWords(journal.amount(of: entry), of: habit),
                                lead: journal.timeWords(entry.createdAt.date),
                                value: habitID == nil ? journal.amountWords(journal.amount(of: entry), of: habit) : nil,
                                chevron: false
                            ) {}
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
                .filter { model.lateDay(of: $0.createdAt.date) == day && (habitID == nil || $0.viceID == habitID) }
                .sorted { $0.createdAt.date < $1.createdAt.date }
        }
    }

    private func label(_ entry: Entry) -> String? {
        guard let habit = journal.habit(entry.viceID) else { return nil }
        return "\(habit.name), \(journal.amountWords(journal.amount(of: entry), of: habit)), \(journal.timeWords(entry.createdAt.date))"
    }
}
