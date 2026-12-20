import Charts
import Engine
import Kit
import Store
import SwiftUI

/// One serving from "What if": a habit with a strength, at a time, never saved.
struct PretendDose: Hashable, Identifiable {
    let id = UUID()
    let habitID: String
    let at: Date
}

/// "What's still in you": the 24 hours around now, a band per substance, bedtime marked, and What if.
struct StillInYouScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(SettingsModel.self) private var settings: SettingsModel?
    @Environment(\.look) private var look
    @State private var pretend: [PretendDose]
    @State private var pretendTime: Date?
    private let bedtimeMinute: Int?

    /// `bedtimeMinute` stands in for the setting where there is none, as in renders.
    init(pretend: [PretendDose] = [], bedtimeMinute: Int? = nil) {
        _pretend = State(initialValue: pretend)
        self.bedtimeMinute = bedtimeMinute
    }

    var body: some View {
        let now = journal.clock()
        let bedtime = BodyLoad.nextBedtime(
            after: now, minute: bedtimeMinute ?? settings?.number(.bedtime) ?? 23 * 60, timeZone: journal.timeZone)
        let real = journal.bodyLoad(bedtime: bedtime)
        let whatIf = pretend.isEmpty ? [] : journal.bodyLoad(bedtime: bedtime, pretend: pretend)
        Page("Habit", back: { navigator.back() }) {
            Text("What's still in you").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            if real.isEmpty {
                Text("Give a habit a strength to see it here.").type(TypeScale.bodyL, .muted).padding(.top, Space.xl)
            }
            ForEach(real, id: \.substance) { band in
                let touched = pretend.contains { journal.substance(of: $0.habitID) == band.substance }
                BandView(
                    band: band, whatIf: touched ? whatIf.first { $0.substance == band.substance } : nil, now: now,
                    bedtime: bedtime, slot: journal.firstHabit(of: band.substance).map { journal.slot(of: $0) } ?? 0,
                    timeZone: journal.timeZone, locale: journal.locale
                )
                .padding(.top, Space.xxl)
            }
            if !journal.servings.isEmpty { whatIfSection(now: now) }
        }
    }

    private func whatIfSection(now: Date) -> some View {
        let time = Binding(
            get: { pretendTime ?? Self.nextHalfHour(after: now, timeZone: journal.timeZone) },
            set: { pretendTime = $0 })
        return VStack(alignment: .leading, spacing: Space.m) {
            Text("What if").type(TypeScale.displayM).accessibilityAddTraits(.isHeader)
            AdaptiveRow {
                Text("At").type(TypeScale.rowTitle)
                Spacer(minLength: 0)
                DatePicker("At", selection: time, displayedComponents: .hourAndMinute)
                    .labelsHidden()
                    .tint(look.palette.accent.color)
                    .environment(\.timeZone, journal.timeZone)
            }
            VStack(spacing: ChoiceRow.gap) {
                ForEach(journal.servings, id: \.id) { habit in
                    ChoiceRow(habit.name, habitSlot: journal.slot(of: habit.id)) {
                        pretend.append(
                            PretendDose(
                                habitID: habit.id,
                                at: Self.within(now: now, clock: time.wrappedValue, timeZone: journal.timeZone)))
                    }
                }
            }
            if !pretend.isEmpty {
                VStack(spacing: 0) {
                    ForEach(pretend) { dose in
                        LinkRow(
                            journal.habits.first { $0.id == dose.habitID }?.name ?? "", lead: clock(dose.at),
                            value: "Remove", chevron: false
                        ) { pretend.removeAll { $0.id == dose.id } }
                    }
                }
                QuietButton("Clear") { pretend = [] }
            }
        }
        .padding(.top, Space.xxxl)
    }

    private func clock(_ t: Date) -> String {
        t.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: journal.locale, timeZone: journal.timeZone))
    }

    /// The picked clock time on the one day that puts it within 12 hours of now, inside the chart.
    static func within(now: Date, clock: Date, timeZone: TimeZone) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let hm = calendar.dateComponents([.hour, .minute], from: clock)
        var day = calendar.dateComponents([.year, .month, .day], from: now)
        day.hour = hm.hour
        day.minute = hm.minute
        let t = calendar.date(from: day) ?? now
        if t < now.addingTimeInterval(-12 * 3600) { return t.addingTimeInterval(86400) }
        if t > now.addingTimeInterval(12 * 3600) { return t.addingTimeInterval(-86400) }
        return t
    }

    static func nextHalfHour(after now: Date, timeZone: TimeZone) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.minute, .second], from: now)
        let past = Double((parts.minute ?? 0) % 30 * 60 + (parts.second ?? 0))
        return now.addingTimeInterval(1800 - past)
    }
}

/// One substance: its label, the sentence, and the 24 hours drawn.
private struct BandView: View {
    let band: BodyLoad.Band
    let whatIf: BodyLoad.Band?
    let now: Date
    let bedtime: Date
    let slot: Int
    let timeZone: TimeZone
    let locale: Locale
    @Environment(\.look) private var look

    private var name: String { band.substance == .caffeine ? "Caffeine" : "Alcohol" }

    private var shown: BodyLoad.Band { whatIf ?? band }

    private var allPoints: [BodyLoad.Point] { band.points + (whatIf?.points ?? []) }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text(name).type(TypeScale.label, .muted)
            Text(shown.sentence).type(TypeScale.bodyL)
            if allPoints.contains(where: { $0.high >= band.substance.clearBelow }) {
                chart
                    // The plot keeps its height and the axis its room at the largest sizes.
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    .padding(.top, Space.l)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(name) over the 24 hours around now. \(shown.sentence)")
            }
        }
    }

    private struct Mark: Identifiable {
        let id: String
        let series: String
        let point: BodyLoad.Point
    }

    /// The real band whole; What if's from the point before its first pretend serving, where the two part.
    private var marks: [Mark] {
        let parts = whatIf.flatMap { w in
            band.points.indices.first { i in
                i < w.points.count && (band.points[i].middle != w.points[i].middle || band.points[i].high != w.points[i].high)
            }
        }
        let pretend = parts.map { Array(whatIf!.points[max(0, $0 - 1)...]) } ?? []
        return band.points.map { Mark(id: "r\($0.at.timeIntervalSince1970)", series: "real", point: $0) }
            + pretend.map { Mark(id: "w\($0.at.timeIntervalSince1970)", series: "whatIf", point: $0) }
    }

    private var top: Double {
        Self.niceTop(max(allPoints.map(\.high).max() ?? 0, band.substance.clearBelow * 4))
    }

    private var start: Date { now.addingTimeInterval(-12 * 3600) }
    private var end: Date { now.addingTimeInterval(12 * 3600) }

    /// Every 6 hours on the clock within the window.
    private var ticks: [Date] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let first = calendar.dateInterval(of: .hour, for: start)?.end ?? start
        return (0..<25).compactMap { h -> Date? in
            let t = first.addingTimeInterval(Double(h) * 3600)
            return t <= end && calendar.component(.hour, from: t) % 6 == 0 ? t : nil
        }
    }

    private func clock(_ t: Date) -> String {
        t.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, timeZone: timeZone))
    }

    private var chart: some View {
        let chart = look.chartLook
        let hue = look.habitInk(slot: slot)
        return Chart {
            ForEach(marks) { m in
                let real = m.series == "real"
                AreaMark(
                    x: .value("Time", m.point.at), yStart: .value("Fast", m.point.low), yEnd: .value("Slow", m.point.high),
                    series: .value("Band", m.series)
                )
                .foregroundStyle(hue.opacity(real ? 0.22 : 0.12))
                .interpolationMethod(chart.interpolation)
                LineMark(x: .value("Time", m.point.at), y: .value("Middle", m.point.middle), series: .value("Line", m.series))
                    .foregroundStyle(hue)
                    .lineStyle(StrokeStyle(lineWidth: chart.lineWidth, dash: real ? [] : [5, 4]))
                    .interpolationMethod(chart.interpolation)
            }
            RuleMark(x: .value("Now", now))
                .foregroundStyle(look.palette.text.color)
                .lineStyle(StrokeStyle(lineWidth: 1.2))
                .annotation(position: .top, alignment: .trailing, spacing: Space.xxs) {
                    Text("Now").type(chart.axis).foregroundStyle(look.palette.text.color)
                }
            if bedtime <= end {
                RuleMark(x: .value("Bed", bedtime))
                    .foregroundStyle(look.palette.muted.color)
                    .lineStyle(StrokeStyle(lineWidth: 1.2, dash: [3, 3]))
                    // Toward the right edge the label ends at its line instead of starting there.
                    .annotation(
                        position: .top, alignment: bedtime > now.addingTimeInterval(8 * 3600) ? .trailing : .leading,
                        spacing: Space.xxs
                    ) {
                        Text("Bed \(clock(bedtime))").type(chart.axis).foregroundStyle(chart.axisInk)
                    }
            }
        }
        .chartXScale(domain: start...end)
        .chartYScale(domain: 0...top)
        .chartXAxis {
            AxisMarks(values: ticks) { value in
                AxisGridLine(stroke: chart.gridStroke).foregroundStyle(chart.grid)
                AxisValueLabel {
                    if let t = value.as(Date.self) { Text(clock(t)).type(chart.axis).foregroundStyle(chart.axisInk) }
                }
            }
        }
        .chartYAxis {
            AxisMarks(values: [0, top]) { _ in
                AxisGridLine(stroke: chart.gridStroke).foregroundStyle(chart.grid)
            }
        }
        // The scale's top inside the plot, so every band's plot spans the same width and their Now lines align.
        .chartOverlay { proxy in
            GeometryReader { geometry in
                if let plot = proxy.plotFrame.map({ geometry[$0] }) {
                    Text(BodyLoad.amount(band.substance, top, locale: locale)).type(chart.axis)
                        .foregroundStyle(chart.axisInk)
                        .padding(.leading, Space.xs)
                        .padding(.top, Space.xxs)
                        .frame(width: plot.width, height: plot.height, alignment: .topLeading)
                        .offset(x: plot.minX, y: plot.minY)
                        .accessibilityHidden(true)
                }
            }
        }
        .chartLegend(.hidden)
        .frame(height: 190)
    }

    static func niceTop(_ v: Double) -> Double {
        for step in [5.0, 10, 20, 25, 50, 100, 150, 200, 250, 300, 400, 500, 750, 1000] where v <= step { return step }
        return (v / 500).rounded(.up) * 500
    }
}

extension JournalModel {
    /// A band for each substance some unarchived habit has a strength in, from the last two days' entries of
    /// unarchived habits, as the frozen app read them; those
    /// with no strength are counted from today's alone. `pretend` adds What if's servings.
    func bodyLoad(bedtime: Date?, pretend: [PretendDose] = []) -> [BodyLoad.Band] {
        let now = clock()
        let figureHabits = habits.filter { !$0.archived }.map(FigureHabit.init(habit:))
        let uses = entries.filter { $0.createdAt.date > now.addingTimeInterval(-48 * 3600) }.map(HabitUse.init(entry:))
        let startOfToday = days.start(of: today)
        let todays = uses.filter { $0.at >= startOfToday }
        return BodyLoad.Substance.allCases.compactMap { substance in
            guard firstHabit(of: substance) != nil else { return nil }
            let read = BodyLoad.doses(substance, uses: uses, habits: figureHabits)
            let pretendDoses = pretend.compactMap { p -> BodyLoad.Dose? in
                guard self.substance(of: p.habitID) == substance, let amount = serving(of: p.habitID) else { return nil }
                return BodyLoad.Dose(at: p.at, amount: amount, pretend: true)
            }
            return BodyLoad.band(
                substance, doses: read.doses + pretendDoses,
                uncounted: BodyLoad.doses(substance, uses: todays, habits: figureHabits).uncounted, now: now,
                bedtime: bedtime, locale: locale, timeZone: timeZone)
        }
    }

    /// The oldest unarchived habit with a strength in `substance`: its colour is the band's.
    func firstHabit(of substance: BodyLoad.Substance) -> String? {
        habits.first { h in
            guard !h.archived, let unit = h.strength?.unit else { return false }
            return (unit == .mg) == (substance == .caffeine)
        }?.id
    }

    func substance(of habitID: String) -> BodyLoad.Substance? {
        guard let unit = habits.first(where: { $0.id == habitID })?.strength?.unit else { return nil }
        return unit == .mg ? .caffeine : .alcohol
    }

    /// One serving's mg or grams at the habit's own strength; nil when it has no amount to count.
    func serving(of habitID: String) -> Double? {
        guard let strength = habits.first(where: { $0.id == habitID })?.strength else { return nil }
        return BodyLoad.dose(FigureStrength(strength), HabitUse(habitID: habitID, at: clock(), measure: 1))
    }

    /// The unarchived habits What if can add a serving of.
    var servings: [Habit] { habits.filter { !$0.archived && serving(of: $0.id) != nil } }
}
