import Actions
import Engine
import Kit
import Store
import SwiftUI

/// The year's cards, worked out on the phone from the whole year's entries: the journal as one dial, then each habit,
/// training and weigh-ins where there is enough to draw.
struct YearScreen: View {
    let year: Int?
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(SettingsModel.self) private var settings
    @State private var read: YearRead?

    private var shown: Int { year ?? Year.inSeason(journal.today) ?? journal.today.year - 1 }

    var body: some View {
        Page("Look back", back: { navigator.back() }) {
            Text("Your \(String(shown))").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            if let read, read.year == shown {
                if let summary = read.summary {
                    Text(YearWords.span(summary, journal: journal)).type(TypeScale.label, .muted).padding(.top, Space.xs)
                    CoverageLine(coverage: read.coverage, range: "the year").padding(.top, Space.s)
                    YearCards(summary: summary, units: settings.units)
                        .padding(.top, Space.l)
                        .vouched(read.coverage)
                } else if read.coverage.isComplete {
                    Text("Nothing logged in \(String(shown)).").type(TypeScale.bodyL, .muted).padding(.top, Space.l)
                } else {
                    CoverageLine(coverage: read.coverage, range: "the year").padding(.top, Space.l)
                }
            } else {
                CoverageLine(coverage: .loading, range: "the year").padding(.top, Space.l)
            }
            if shown == journal.today.year {
                RowGroup {
                    LinkRow("Write my year") { navigator.start(.letterWrite(.thisYear)) }
                }
            }
        }
        .task(id: "\(shown) \(journal.wholeRevision)") { read = await YearRead.load(shown, journal: journal) }
    }
}

/// The year's cards one at a time: a swipe, or a tap at either side, goes on, and each dial draws itself round as it arrives.
private struct YearCards: View {
    let summary: YearSummary
    let units: MassUnits
    @State private var at: Int? = 0
    @State private var arrived: Set<Int> = []
    @State private var width: CGFloat = 1
    @Environment(\.look) private var look
    /// Set in a render, which would catch the dial half drawn.
    @Environment(\.ambientTime) private var fixed

    var body: some View {
        let cards = summary.cards, shown = at ?? 0
        VStack(spacing: Space.l) {
            if cards.count > 1 {
                HStack(spacing: Space.xxs) {
                    ForEach(cards.indices, id: \.self) { i in
                        Capsule().fill(i <= shown ? look.palette.text.color : look.palette.line.color).frame(height: 4)
                    }
                }
                .accessibilityHidden(true)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(cards.indices, id: \.self) { i in
                        Pane { YearCardView(card: cards[i], summary: summary, units: units) }
                            .environment(\.yearDrawn, look.reduceMotion || fixed != nil || arrived.contains(i) ? 1 : 0)
                            .containerRelativeFrame(.horizontal)
                            .id(i)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $at)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .onTapGesture { place in
                if place.x > width * 0.7 { step(1, cards.count) } else if place.x < width * 0.3 { step(-1, cards.count) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityScrollAction { edge in step(edge == .leading ? -1 : 1, cards.count) }
        .onChange(of: shown, initial: true) { _, i in
            withAnimation(.easeInOut(duration: 1.1)) { _ = arrived.insert(i) }
        }
    }

    private func step(_ by: Int, _ count: Int) {
        let to = min(max((at ?? 0) + by, 0), count - 1)
        withAnimation(look.change()) { at = to }
    }
}

/// The year's entries, sessions and weigh-ins, folded into its cards.
struct YearRead {
    let year: Int
    let summary: YearSummary?
    let coverage: Coverage

    @MainActor static func load(_ year: Int, journal: JournalModel) async -> YearRead {
        let first = DayKey(year: year, month: 1, day: 1)!
        let range = await journal.rangeRead(from: first)
        let sessions = await journal.allRecords(.trainingSessions).compactMap(\.sessionLog)
        let weighIns = await journal.allRecords(.weighIns).compactMap(\.weighIn)
        let days = JournalDays(
            dayModel: journal.days, habits: journal.habits.map(HabitInfo.init(habit:)),
            uses: range.history.entries.map(HabitUse.init(entry:)))
        let today = journal.today
        let summary = await Task.detached(priority: .userInitiated) {
            Year.summary(year, journal: days, today: today, sessions: sessions, weighIns: weighIns)
        }.value
        return YearRead(year: year, summary: summary, coverage: range.coverage)
    }
}

/// One card: what it covers, its name, the dial with its figure in the middle, then its rows.
struct YearCardView: View {
    let card: YearCard
    let summary: YearSummary
    let units: MassUnits
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    var body: some View {
        switch card {
        case .journal: cover
        case .habit(let habit): habitCard(habit)
        case .training(let training): trainingCard(training)
        case .weight(let weight): weightCard(weight)
        }
    }

    private var cover: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            YearDial(
                summary: summary,
                rings: summary.habits.map { YearRing(daily: $0.daily, color: look.habitFill(slot: journal.slot(of: $0.id))) },
                label: "\(String(summary.year)) as a dial, one ring for each habit, oldest outside"
            ) {
                YearCentre(figure: YearWords.count(summary.daysLogged), words: summary.daysLogged == 1 ? "day logged" : "days logged")
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(summary.habits, id: \.id) { habit in
                    YearFactRow(label: journal.habit(habit.id)?.name ?? "A habit", slot: journal.slot(of: habit.id)) {
                        Text(amount(habit.total, habit.id))
                    }
                }
                if summary.clearDays > 0 {
                    YearFactRow(label: "Days with nothing logged") {
                        Text(YearWords.of(summary.clearDays, summary.spanDays))
                    }
                }
            }
        }
    }

    private func habitCard(_ h: HabitYear) -> some View {
        let slot = journal.slot(of: h.id)
        let name = journal.habit(h.id)?.name ?? "A habit"
        return VStack(alignment: .leading, spacing: Space.l) {
            YearCardHeading(kicker: YearWords.since(summary.start, year: summary.year, journal: journal), title: name)
                .foregroundStyle(look.habitInk(slot: slot))
            YearDial(
                summary: summary, rings: [YearRing(daily: h.daily, color: look.habitFill(slot: slot))],
                busiest: h.busiest?.month, quietest: h.quietest?.month, mark: look.habitInk(slot: slot),
                label: habitLabel(h, name: name)
            ) {
                YearCentre(
                    figure: YearWords.number(h.total, journal: journal), words: unitWord(h.total, h.id),
                    under: h.total == Double(h.daysLogged) ? nil : "on \(YearWords.count(h.daysLogged)) \(h.daysLogged == 1 ? "day" : "days")")
            }
            VStack(alignment: .leading, spacing: 0) {
                if let b = h.busiest {
                    YearFactRow(label: "Busiest month", detail: perDay(b, h.id)) {
                        YearMonthMark(color: look.habitInk(slot: slot), filled: true)
                    }
                }
                if let q = h.quietest {
                    YearFactRow(label: "Quietest month", detail: perDay(q, h.id)) {
                        YearMonthMark(color: look.habitInk(slot: slot), filled: false)
                    }
                }
                YearFactRow(label: "Days with an entry") { Text(YearWords.of(h.daysLogged, summary.spanDays)) }
            }
        }
    }

    private func trainingCard(_ t: TrainingYear) -> some View {
        var minutes = [Double](repeating: 0, count: summary.dayCount)
        for (day, m) in t.minutesOn { minutes[day] = Double(max(1, m)) }
        return VStack(alignment: .leading, spacing: Space.l) {
            YearCardHeading(kicker: YearWords.since(t.first, year: summary.year, journal: journal), title: "Training")
            YearDial(
                summary: summary, rings: [YearRing(daily: minutes, color: look.palette.text.color, full: 60, reach: 0.5, wash: false)],
                label: "\(YearWords.count(t.sessions)) \(t.sessions == 1 ? "session" : "sessions") marked on \(String(summary.year))"
            ) {
                YearCentre(figure: YearWords.count(t.sessions), words: t.sessions == 1 ? "session" : "sessions")
            }
            VStack(alignment: .leading, spacing: 0) {
                if t.minutes > 0 { YearFactRow(label: "Time trained") { Text(YearWords.trained(t)) } }
                YearFactRow(label: "First session") { Text(YearWords.date(t.first, journal: journal)) }
            }
        }
    }

    private func weightCard(_ w: WeightYear) -> some View {
        let model = journal.days
        let low = w.all.map(\.kg).min() ?? 0
        let high = w.all.map(\.kg).max() ?? 0
        let trace: [(day: Int, value: Double)] = w.all.map { m in
            (summary.index(model.day(containing: m.at)), high == low ? 0.5 : (m.kg - low) / (high - low))
        }
        let latest = journal.weightWords(kg: w.latest.kg, units: units)
        let split = latest.split(separator: " ", maxSplits: 1).map(String.init)
        let change = w.latest.kg - w.first.kg
        let firstDay = model.day(containing: w.first.at)
        let latestDay = model.day(containing: w.latest.at)
        return VStack(alignment: .leading, spacing: Space.l) {
            YearCardHeading(kicker: YearWords.since(firstDay, year: summary.year, journal: journal), title: "Weigh-ins")
            YearDial(
                summary: summary, trace: trace,
                label: "\(YearWords.count(w.days.count)) weigh-ins marked on \(String(summary.year))"
            ) {
                YearCentre(figure: split.first ?? latest, words: split.count > 1 ? split[1] : "", under: YearWords.date(latestDay, journal: journal))
            }
            VStack(alignment: .leading, spacing: 0) {
                YearFactRow(label: "First", detail: YearWords.date(firstDay, journal: journal)) {
                    Text(journal.weightWords(kg: w.first.kg, units: units))
                }
                YearFactRow(label: "Latest", detail: YearWords.date(latestDay, journal: journal)) { Text(latest) }
                YearFactRow(label: "Change") {
                    Text(abs(change) < 0.05 ? "No change" : "\(journal.weightWords(kg: abs(change), units: units)) \(change < 0 ? "less" : "more")")
                }
            }
        }
    }

    private func habitLabel(_ h: HabitYear, name: String) -> String {
        var parts = ["\(name) through \(String(summary.year))"]
        if let b = h.busiest { parts.append("busiest in \(YearWords.month(b.month, journal: journal))") }
        if let q = h.quietest { parts.append("quietest in \(YearWords.month(q.month, journal: journal))") }
        return parts.joined(separator: ", ")
    }

    private func amount(_ value: Double, _ id: String) -> String {
        guard let habit = journal.habit(id) else { return YearWords.number(value, journal: journal) }
        return journal.amountWords(value, of: habit)
    }

    /// "cups", "glass": the unit alone, for under a dial's figure.
    private func unitWord(_ value: Double, _ id: String) -> String {
        let words = amount(value, id)
        return words.split(separator: " ", maxSplits: 1).dropFirst().first.map(String.init) ?? ""
    }

    private func perDay(_ m: YearMonth, _ id: String) -> String {
        "\(YearWords.month(m.month, journal: journal)) · \(amount((m.perDay * 10).rounded() / 10, id)) a day"
    }
}

struct YearCardHeading: View {
    let kicker: String
    let title: String
    @Environment(\.look) private var look

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xxs) {
            Text(kicker).type(TypeScale.label, .muted)
            Text(title).font(look.font(TypeScale.displayL)).tracking(TypeScale.displayL.tracking).accessibilityAddTraits(.isHeader)
        }
    }
}

/// The figure in the middle of a dial.
struct YearCentre: View {
    let figure: String
    let words: String
    var under: String?

    var body: some View {
        VStack(spacing: 0) {
            Text(figure).type(TypeScale.countXL).lineLimit(1)
            if !words.isEmpty { Text(words).type(TypeScale.bodyL).lineLimit(1) }
            if let under { Text(under).type(TypeScale.bodyS, .muted).lineLimit(1) }
        }
        .multilineTextAlignment(.center)
    }
}

/// A label, an optional line under it and its value at the trailing edge; stacked at the accessibility sizes.
struct YearFactRow<Value: View>: View {
    let label: String
    var detail: String?
    var slot: Int?
    @ViewBuilder let value: () -> Value
    @Environment(\.look) private var look

    var body: some View {
        AdaptiveRow {
            HStack(spacing: Space.s) {
                if let slot { HabitDot(slot: slot, diameter: 10) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(label).type(TypeScale.label)
                    if let detail { Text(detail).type(TypeScale.bodyS, .muted) }
                }
            }
            Spacer(minLength: Space.s)
            value().type(TypeScale.body, .muted)
        }
        .padding(.vertical, Space.s)
        .frame(maxWidth: .infinity, minHeight: Sizes.hitTarget, alignment: .leading)
        .rowRule()
        .accessibilityElement(children: .combine)
    }
}

/// The key to the dial's month marks: filled for busiest, hollow for quietest, drawn as the dial draws them.
struct YearMonthMark: View {
    let color: Color
    let filled: Bool
    @Environment(\.look) private var look

    var body: some View {
        Canvas { context, size in
            var arc = Path()
            let r = size.height * 2.2
            let c = CGPoint(x: size.width / 2, y: size.height * 2.6)
            arc.addArc(center: c, radius: r, startAngle: .radians(-.pi / 2 - 0.5), endAngle: .radians(-.pi / 2 + 0.5), clockwise: false)
            context.stroke(arc, with: .color(color), style: StrokeStyle(lineWidth: 6, lineCap: .round))
            if !filled {
                context.stroke(arc, with: .color(look.palette.bg.color), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            }
        }
        .frame(width: 28, height: 12)
        .accessibilityHidden(true)
    }
}

enum YearWords {
    private static func style(_ journal: JournalModel) -> Date.FormatStyle {
        var style = Date.FormatStyle(locale: journal.locale, timeZone: journal.timeZone)
        style.calendar = Calendar(identifier: .gregorian)
        return style
    }

    @MainActor private static func noon(_ day: DayKey, _ journal: JournalModel) -> Date {
        journal.days.start(of: day).addingTimeInterval(12 * 3600)
    }

    /// "October".
    @MainActor static func month(_ m: Int, journal: JournalModel) -> String {
        noon(DayKey(year: 2000, month: m, day: 15)!, journal).formatted(style(journal).month(.wide))
    }

    /// "O": a month's letter around the dial.
    @MainActor static func monthLetter(_ m: Int, journal: JournalModel) -> String {
        noon(DayKey(year: 2000, month: m, day: 15)!, journal).formatted(style(journal).month(.narrow))
    }

    /// "14 October".
    @MainActor static func date(_ day: DayKey, journal: JournalModel) -> String {
        noon(day, journal).formatted(style(journal).day().month(.wide))
    }

    /// "Since 14 October, so far", "January to today".
    @MainActor static func span(_ s: YearSummary, journal: JournalModel) -> String {
        let since = date(s.start, journal: journal)
        switch (s.beganLate, s.running) {
        case (true, true): return "Since \(since), so far"
        case (true, false): return "Since \(since)"
        case (false, true): return "January to today"
        case (false, false): return "January to December"
        }
    }

    /// The year, or when its part began after January, the day it began.
    @MainActor static func since(_ first: DayKey, year: Int, journal: JournalModel) -> String {
        first.month > 1 ? "Since \(date(first, journal: journal))" : String(year)
    }

    static func count(_ n: Int) -> String { n.formatted(.number) }

    @MainActor static func number(_ x: Double, journal: JournalModel) -> String { journal.number(x) }

    /// "41 of 344".
    static func of(_ n: Int, _ span: Int) -> String { "\(count(n)) of \(count(span))" }

    static func time(_ minutes: Int) -> String {
        minutes >= 120 ? "\(count(Int((Double(minutes) / 60).rounded()))) hours" : "\(count(minutes)) minutes"
    }

    /// Every timed session, or which of them the time is for.
    static func trained(_ t: TrainingYear) -> String {
        t.timed == t.sessions ? time(t.minutes) : "\(time(t.minutes)) over \(count(t.timed)) timed \(t.timed == 1 ? "session" : "sessions")"
    }
}
