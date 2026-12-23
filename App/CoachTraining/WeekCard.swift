import Actions
import Engine
import Kit
import Store
import SwiftUI

/// One training week in the conversation: its seven days, each session as the figure that does it, what the coach
/// changed ringed, and the day tapped laid out under them. A proposed week is taken up on the card.
struct WeekCard: View {
    let start: DayKey
    /// The coach's sessions for a week not yet in the plan; nil draws the plan as it stands.
    var proposed: [(day: DayKey, spec: SessionSpec)]?
    var busy = false
    var use: (() -> Void)?

    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look
    @State private var picked: DayKey?

    private struct Session {
        let title: String
        let minutes: Int
        let steps: [StepSpec]
        var done = false
        var changed = false
    }

    var body: some View {
        let week = sessions
        let days = week.keys.sorted()
        let shown = picked ?? days.first { week[$0]?.contains(where: \.changed) == true } ?? days.first { $0 >= journal.today } ?? days.first
        VStack(alignment: .leading, spacing: Space.l) {
            Text(title).type(TrainType.eyebrow, .muted).textCase(.uppercase)
            HStack(spacing: Space.xxs) {
                ForEach(0..<7, id: \.self) { i in
                    let day = start.adding(days: i)
                    column(day, week[day] ?? [], picked: day == shown).frame(maxWidth: .infinity)
                }
            }
            if let shown, let of = week[shown] {
                ForEach(Array(of.enumerated()), id: \.offset) { _, s in detail(s, on: shown) }
            }
            if let use { PrimaryButton("Use this week", enabled: !busy, action: use) }
        }
        .padding(Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(.pane)
        .changes(on: picked)
        .accessibilityElement(children: .contain)
    }

    private var title: String {
        let monday = journal.today.adding(days: 1 - journal.days.weekday(journal.today))
        return start == monday ? "This week" : start == monday.adding(days: 7) ? "Next week" : "Week of \(journal.dayWords(start))"
    }

    // MARK: The days

    private func column(_ day: DayKey, _ of: [Session], picked: Bool) -> some View {
        let holds = of.map { $0.title + ($0.done ? ", done" : $0.changed ? ", new" : "") }.joined(separator: ", ")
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
            let ring = of.contains(where: \.changed)
            ZStack(alignment: .topTrailing) {
                shape.fill(picked ? look.palette.accent.color.opacity(0.16) : look.palette.surface.color)
                ExerciseFigure(figure: figure(s), animate: false).padding(Space.xxs).opacity(s.done ? 0.45 : 1)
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

    private func detail(_ s: Session, on day: DayKey) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            HStack(spacing: Space.m) {
                ExerciseFigure(figure: figure(s), animate: !s.done).frame(width: 84, height: 84)
                VStack(alignment: .leading, spacing: Space.xxs) {
                    Text(s.title).type(TypeScale.displayM).fixedSize(horizontal: false, vertical: true)
                    Text("\(journal.dayWords(day)), \(s.done ? "done" : "\(s.minutes) min")").type(TypeScale.body, .muted)
                }
            }
            let work = s.steps.filter { $0.variant != "warm-up" }
            VStack(spacing: Space.xs) {
                ForEach(Array(work.enumerated()), id: \.offset) { _, x in
                    HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                        Text(x.name ?? menuName(x.variant) ?? "A step").type(TypeScale.body)
                        Spacer(minLength: Space.s)
                        Text(StepWords.dose(x, journal: journal)).type(TypeScale.body, .muted).multilineTextAlignment(.trailing)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    // MARK: What each day holds

    private var sessions: [DayKey: [Session]] {
        var out: [DayKey: [Session]] = [:]
        let end = start.adding(days: 7)
        var now: [(day: DayKey, spec: SessionSpec)] = []
        if let week = authoredWeek(for: start, in: journal.coachState.weeks) {
            now = week.sessions.compactMap { p in DayKey(parsing: p.ref.day).map { ($0, p.snapshot.spec) } }
        } else {
            now = journal.scheduled(count: 21).compactMap { s in snapshotOf(s.plan).map { (journal.days.day(containing: s.at), $0.spec) } }
        }
        for log in journal.sessionLogs where log.outcome != .skipped {
            guard let day = DayKey(parsing: log.plannedFor), day >= start, day < end, let spec = log.served?.spec else { continue }
            out[day, default: []].append(Session(title: spec.title, minutes: sessionMinutes(spec), steps: spec.steps, done: true))
        }
        let next = proposed ?? now
        let old = Dictionary(grouping: now, by: \.day).mapValues { $0.map(\.spec) }
        let same = { (p: (day: DayKey, spec: SessionSpec)) in old[p.day]?.contains { $0.title == p.spec.title && $0.steps == p.spec.steps } == true }
        // A week that is new from end to end has nothing to ring.
        let rings = proposed != nil && next.contains(where: same)
        for p in next where p.day >= start && p.day < end {
            if out[p.day]?.contains(where: { $0.done && $0.title == p.spec.title }) == true { continue }
            out[p.day, default: []].append(
                Session(title: p.spec.title, minutes: sessionMinutes(p.spec), steps: p.spec.steps, changed: rings && !same(p)))
        }
        return out
    }
}

/// A step's dose as the coach's cards write it: "4 × 12–15 · 16 kg", "40 min".
@MainActor enum StepWords {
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
