import Actions
import Engine
import Kit
import Store
import SwiftUI

/// One training week in the conversation: its seven days, each session as the figure that does it, what the coach
/// changed ringed, and one session laid out under them with the old lines struck through beside the new. A proposed week
/// is taken up on the card.
struct WeekCard: View {
    let start: DayKey
    /// The coach's sessions for a week not yet in the plan; nil draws the plan as it stands.
    var proposed: [PlanChange.Planned]?
    /// What a reply changed in this week; nil for a week only shown.
    var change: PlanChange?
    var busy = false
    var use: (() -> Void)?

    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var picked: DayKey?

    private struct Session {
        let title: String
        var minutes = 0
        var steps: [StepSpec] = []
        var done = false
        var change: PlanChange.Session?
        /// The change's lines the session still holds.
        var lines: [PlanChange.Line] = []
    }

    var body: some View {
        let change = change ?? proposed.flatMap(against)
        let week = sessions(change)
        let days = week.keys.sorted()
        let changed = days.filter { week[$0]?.contains { $0.change != nil } == true }
        let shown = picked ?? changed.first ?? days.first { $0 >= journal.today } ?? days.first
        VStack(alignment: .leading, spacing: Space.l) {
            Text(title).type(TrainType.eyebrow, .muted).textCase(.uppercase)
            HStack(spacing: Space.xxs) {
                ForEach(0..<7, id: \.self) { i in
                    let day = start.adding(days: i)
                    column(day, week[day] ?? [], picked: day == shown).frame(maxWidth: .infinity)
                }
            }
            if let shown, let of = week[shown] {
                ForEach(Array(of.enumerated()), id: \.offset) { _, s in
                    detail(s, on: shown, listed: change == nil || s.change != nil)
                }
            }
            if !changed.isEmpty, let later = change?.later { Text(later).type(TypeScale.body, .muted) }
            if let use { PrimaryButton("Use this week", enabled: !busy, action: use) }
        }
        .padding(Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(.pane)
        .changes(on: picked)
        .accessibilityElement(children: .contain)
    }

    /// A proposed week against the plan; nil when it is new from end to end, which has nothing to mark.
    private func against(_ proposed: [PlanChange.Planned]) -> PlanChange? {
        let ahead = proposed.filter { $0.day >= journal.today }
        let sessions = PlanChange.between(PlanChange.ahead(start, journal), ahead, journal: journal)
        return sessions.filter { !$0.gone }.count < ahead.count ? PlanChange(sessions: sessions) : nil
    }

    private var title: String {
        let monday = journal.today.adding(days: 1 - journal.days.weekday(journal.today))
        return start == monday ? "This week" : start == monday.adding(days: 7) ? "Next week" : "Week of \(journal.dayWords(start))"
    }

    // MARK: The days

    private func column(_ day: DayKey, _ of: [Session], picked: Bool) -> some View {
        let holds = of.map { $0.title + ($0.done ? ", done" : $0.change?.gone == true ? ", taken out" : $0.change != nil ? ", changed" : "") }.joined(separator: ", ")
        return Button {
            self.picked = day
        } label: {
            VStack(spacing: Space.xs) {
                Text(letter(day)).type(TypeScale.label, day == journal.today ? .text : .muted)
                tile(of, picked: picked)
                .frame(height: Sizes.hitTarget)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(of.isEmpty)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityLabel("\(journal.dayWords(day)), \(of.isEmpty ? "rest" : holds)")
        .accessibilityAddTraits(picked ? .isSelected : [])
    }

    @ViewBuilder private func tile(_ of: [Session], picked: Bool) -> some View {
        if let s = of.first {
            let shape = RoundedRectangle(cornerRadius: look.corner(Radius.tile), style: .continuous)
            let ring = of.contains { $0.change != nil }
            ZStack(alignment: .topTrailing) {
                shape.fill(picked ? look.palette.accent.color.opacity(0.16) : look.palette.surface.color)
                ExerciseFigure(figure: figure(s), animate: false).padding(Space.xxs).padding(.trailing, of.count > 1 ? Space.s : 0).opacity(s.done || s.change?.gone == true ? 0.45 : 1)
                if of.count > 1 { Text("\(of.count)").type(TypeScale.label).padding(Space.xxs) }
                shape.strokeBorder(ring ? look.palette.accent.color : look.palette.line.color, lineWidth: ring ? 2 : 1)
            }
        } else {
            Circle().fill(look.palette.line.color).frame(width: 6, height: 6)
        }
    }

    private func letter(_ day: DayKey) -> String { String(journal.dayWords(day).prefix(1)) }

    private func figure(_ s: Session) -> String {
        let main = s.steps.first { $0.sets != nil } ?? s.steps.last { $0.variant != "warm-up" } ?? s.steps.first
        return main.map { Fig.id(forMove: $0.variant) } ?? "generic"
    }

    // MARK: The day tapped

    private func detail(_ s: Session, on day: DayKey, listed: Bool) -> some View {
        let gone = s.change?.gone == true
        return VStack(alignment: .leading, spacing: Space.s) {
            HStack(spacing: Space.m) {
                ExerciseFigure(figure: figure(s), animate: !s.done && !gone).frame(width: 84, height: 84).opacity(gone ? 0.45 : 1)
                VStack(alignment: .leading, spacing: Space.xxs) {
                    Text(s.title).strikethrough(gone).type(TypeScale.displayM, gone ? .muted : .text).fixedSize(horizontal: false, vertical: true)
                    when(s, day)
                }
            }
            if let eased = eased(s, on: day) { Text(eased).type(TypeScale.body, .muted) }
            if listed && !gone {
                VStack(spacing: Space.xs) {
                    ForEach(Array(s.steps.filter { $0.variant != "warm-up" }.enumerated()), id: \.offset) { _, x in line(x, of: s) }
                    ForEach(Array(s.lines.filter { $0.now == nil }.enumerated()), id: \.offset) { _, went in
                        Text(went.wasName ?? "").strikethrough().type(TypeScale.body, .muted).frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityLabel("\(went.wasName ?? ""), taken out")
                    }
                }
            }
        }
    }

    private func when(_ s: Session, _ day: DayKey) -> some View {
        let was = s.change?.wasDay.flatMap(DayKey.init(parsing:)).map(journal.dayWords)
        let words = s.done ? "\(journal.dayWords(day)), done" : s.change?.gone == true ? journal.dayWords(day) : "\(journal.dayWords(day)), \(s.minutes) min"
        return VStack(alignment: .leading, spacing: 0) {
            if let was { Text(was).strikethrough().type(TypeScale.body, .muted).accessibilityLabel("Was \(was)") }
            Text(words).type(TypeScale.body, was == nil ? .muted : .accent)
        }
    }

    /// A step: its name and dose, a changed one in the accent with what stood there struck through.
    private func line(_ x: StepSpec, of s: Session) -> some View {
        let dose = StepWords.dose(x, journal: journal)
        let changed = s.lines.first { $0.variant == x.variant && $0.now == dose }
        let renamed = changed != nil && changed?.wasDose == nil
        let large = textSize.isAccessibilitySize
        let across = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Space.s))
        return across {
            VStack(alignment: .leading, spacing: 0) {
                if let was = changed?.wasName { Text(was).strikethrough().type(TypeScale.body, .muted) }
                Text(StepWords.name(x)).type(TypeScale.body, renamed ? .accent : .text)
            }
            if !large { Spacer(minLength: Space.s) }
            VStack(alignment: large ? .leading : .trailing, spacing: 0) {
                if let was = changed?.wasDose { Text(was).strikethrough().type(TypeScale.body, .muted) }
                Text(dose).type(TypeScale.body, changed?.wasDose == nil ? .muted : .accent)
            }
            .multilineTextAlignment(large ? .leading : .trailing)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(StepWords.name(x)), \(dose)" + ((changed?.wasName ?? changed?.wasDose).map { ", was \($0)" } ?? ""))
    }

    // MARK: What each day holds

    /// The plan's sessions from `start` on, as far as it is known. Today's are the ones the player starts, eased or not.
    static func planned(_ start: DayKey, _ journal: JournalModel) -> [PlanChange.Planned] {
        let ahead = journal.scheduled(count: 21).compactMap { s in snapshotOf(s.plan).map { (journal.days.day(containing: s.at), $0.spec) } }
        guard let week = authoredWeek(for: start, in: journal.coachState.weeks) else { return ahead }
        let written = week.sessions.compactMap { p in DayKey(parsing: p.ref.day).map { ($0, p.snapshot.spec) } }
        return written.filter { $0.0 != journal.today } + ahead.filter { $0.0 == journal.today }
    }

    private func eased(_ s: Session, on day: DayKey) -> String? {
        guard day == journal.today, !s.done, proposed == nil else { return nil }
        return journal.scheduled().first { journal.days.day(containing: $0.at) == day && $0.plan.title == s.title }.flatMap(journal.eased)
    }

    private func sessions(_ change: PlanChange?) -> [DayKey: [Session]] {
        var out: [DayKey: [Session]] = [:]
        let end = start.adding(days: 7)
        for log in journal.sessionLogs where log.outcome != .skipped {
            guard let day = DayKey(parsing: log.plannedFor), day >= start, day < end, let spec = log.served?.spec else { continue }
            out[day, default: []].append(Session(title: spec.title, minutes: sessionMinutes(spec), steps: spec.steps, done: true))
        }
        for p in proposed ?? Self.planned(start, journal) where p.day >= start && p.day < end {
            if out[p.day]?.contains(where: { $0.done && $0.title == p.spec.title }) == true { continue }
            var s = Session(title: p.spec.title, minutes: sessionMinutes(p.spec), steps: p.spec.steps)
            if let made = change?.sessions.first(where: { $0.day == p.day.text && $0.title == s.title && !$0.gone }) {
                s.lines = standing(made.lines, in: p.spec)
                if !s.lines.isEmpty || made.added || made.wasDay != nil { s.change = made }
            }
            out[p.day, default: []].append(s)
        }
        for went in change?.sessions ?? [] where went.gone {
            guard let day = DayKey(parsing: went.day), out[day]?.contains(where: { $0.title == went.title }) != true else { continue }
            out[day, default: []].append(Session(title: went.title, change: went))
        }
        return out
    }

    private func standing(_ lines: [PlanChange.Line], in spec: SessionSpec) -> [PlanChange.Line] {
        let variants = Set(spec.steps.map(\.variant))
        let doses = Set(spec.steps.map { "\($0.variant) \(StepWords.dose($0, journal: journal))" })
        return lines.filter { l in
            guard let now = l.now else { return !variants.contains(l.variant) }
            return doses.contains("\(l.variant) \(now)")
        }
    }
}

/// A step's dose as the coach's cards write it: "4 × 12–15 · 16 kg", "40 min".
@MainActor enum StepWords {
    static func name(_ x: StepSpec) -> String { x.name ?? menuName(x.variant) ?? "A step" }

    static func dose(_ x: StepSpec, journal: JournalModel) -> String {
        if let s = x.seconds { return s < 60 ? "\(s) s" : "\(Int((Double(s) / 60).rounded())) min" }
        let sets = [x.sets.map { "\($0)" }, x.reps].compactMap { $0 }.joined(separator: " × ")
        return [sets, x.kg.map { "\(journal.number($0)) kg" }].compactMap { $0 }.joined(separator: " · ")
    }
}

/// A training block the coach proposed: its phases as lengths of one bar, its re-tests, and Use it.
struct BlockPlanCard: View {
    let input: PlanSetBlock.Input
    var busy = false
    let use: () -> Void
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text("\(input.weeks) weeks").type(TrainType.eyebrow, .muted).textCase(.uppercase)
                Text(input.goal).type(TypeScale.displayM).fixedSize(horizontal: false, vertical: true)
            }
            GeometryReader { box in
                let gaps = CGFloat(max(input.phases.count - 1, 0)) * Space.xxs
                HStack(spacing: Space.xxs) {
                    ForEach(Array(input.phases.enumerated()), id: \.offset) { i, p in
                        RoundedRectangle(cornerRadius: look.corner(Space.xxs))
                            .fill(look.palette.accent.color.opacity(0.35 + 0.65 * Double(i + 1) / Double(input.phases.count)))
                            .frame(width: (box.size.width - gaps) * CGFloat(p.weeks) / CGFloat(max(input.weeks, 1)))
                    }
                }
            }
            .frame(height: Space.m)
            .accessibilityHidden(true)
            VStack(spacing: Space.xs) {
                ForEach(Array(input.phases.enumerated()), id: \.offset) { _, p in row(p.name, p.weeks == 1 ? "1 week" : "\(p.weeks) weeks") }
                ForEach(Array((input.retests ?? []).enumerated()), id: \.offset) { _, t in
                    row(t.title, DayKey(parsing: t.day).map(journal.dayWords) ?? t.day)
                }
            }
            PrimaryButton("Use this block", enabled: !busy, action: use)
        }
        .padding(Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(.pane)
    }

    private func row(_ name: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(name).type(TypeScale.body)
            Spacer(minLength: Space.s)
            Text(value).type(TypeScale.body, .muted)
        }
        .accessibilityElement(children: .combine)
    }
}
