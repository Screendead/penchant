import Actions
import Engine
import Kit
import Store
import SwiftUI

/// The Training place: today's session as a figure doing it with Start, else a figure at rest and what is next; then
/// this week as a strip and the last weeks' minutes as bars.
struct TrainingScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        VStack(spacing: 0) {
            PlaceHeader("Training")
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    TrainingHero()
                    if journal.trainingProfile != nil {
                        WeekStrip().padding(.top, Space.xl)
                        if journal.minutesByWeek(8).contains(where: { $0 > 0 }) {
                            WeekMinutes().padding(.top, Space.xs)
                        }
                    }
                    RowCard { QuietRow("Training settings") { navigator.open(.trainingSettings) } }
                        .padding(.top, Space.l)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Space.gutter)
                .padding(.bottom, Space.l)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

/// The top of Training: a figure doing the session's first exercise above its name, length and Start. With no session
/// left today it rests: another day's exercise under "Rest day" reads as today's.
struct TrainingHero: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(SessionHost.self) private var host

    var body: some View {
        let next = journal.scheduled(count: 14).first
        let today = journal.today
        let onToday = next.map { journal.days.day(containing: $0.at) == today } ?? false
        VStack(alignment: .leading, spacing: 0) {
            if let run = host.run, !run.finished {
                figure(run.current.map { Fig.id(for: $0.block) } ?? Fig.id(for: run.plan))
                SectionHeading("Now").padding(.top, Space.l)
                title(run.plan.title)
                PrimaryButton("Open") { navigator.start(.player) }.padding(.top, Space.xl)
            } else if journal.trainingProfile == nil {
                figure("walk")
                title("No plan yet").padding(.top, Space.l)
                PrimaryButton("Set up training") { navigator.start(.trainingSetup) }.padding(.top, Space.xl)
            } else if let next, onToday {
                figure(Fig.id(for: next.plan))
                SectionHeading("Today, \(journal.timeWords(next.at))")
                    .padding(.top, Space.l)
                opening(next) { title("\(next.plan.title), \(next.plan.minutes) min") }
                StepStrip(plan: next.plan).padding(.top, Space.xs)
                if let eased = journal.eased(next) { Text(eased).type(TypeScale.body, .muted).padding(.top, Space.xs) }
                PrimaryButton("Start") { start(next) }.padding(.top, Space.xl)
                RowCard {
                    ForEach(journal.scheduled().dropFirst().filter { journal.days.day(containing: $0.at) == today }, id: \.ref) { other in
                        QuietRow("\(other.plan.title), \(other.plan.minutes) min") {
                            if let ref = other.ref { navigator.start(.plannedSession(ref: ref)) }
                        }
                    }
                }
                .padding(.top, Space.s)
            } else {
                let done = journal.sessionLogs.last { journal.doneOn($0) == today && $0.outcome != .skipped }
                figure("hammock")
                SectionHeading("Today").padding(.top, Space.l)
                title(done.map { "\(journal.sessionTitle($0))\($0.outcome == .partial ? ", part" : "") done" } ?? "Rest day")
                let owed = journal.owedFirst.flatMap { ref in journal.closedSession(ref).map { (ref: ref, session: $0) } }
                if owed != nil || next != nil {
                    RowCard {
                        if let owed {
                            QuietRow("Make up \(owed.session.plan.title) from \(journal.dayWords(owed.session.day))") {
                                navigator.start(.plannedSession(ref: owed.ref))
                            }
                        }
                        if let next {
                            opening(next) { Text("Next: \(next.plan.title), \(when(next))").type(TypeScale.bodyL, .muted) }
                        }
                    }
                    .padding(.top, Space.l)
                }
            }
        }
        .padding(.top, Space.s)
    }

    private func figure(_ id: String) -> some View {
        ExerciseFigure(figure: id)
            .frame(maxWidth: .infinity)
            .frame(height: Self.stage)
            .id(id)
    }

    /// The figure's box; a drawing, so it keeps its size at every text size.
    static let stage: CGFloat = 220

    /// A session's name leads to its page: its steps, and moving, skipping or changing it.
    private func opening(_ s: ScheduledSession, @ViewBuilder _ words: () -> some View) -> some View {
        Button { if let ref = s.ref { navigator.start(.plannedSession(ref: ref)) } } label: {
            HStack(spacing: Space.s) {
                words().multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                if s.ref != nil { Chevron() }
            }
            .padding(.vertical, Space.s)
            .frame(minHeight: Sizes.hitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(SkinPress(.linkRow))
    }

    private func title(_ words: String) -> some View {
        Text(words).type(TypeScale.displayXL).fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader).padding(.top, Space.xs)
    }

    private func when(_ s: ScheduledSession) -> String {
        let day = journal.days.day(containing: s.at)
        let words = journal.today.days(to: day) == 1 ? "tomorrow" : journal.dayWords(day)
        return "\(words) \(journal.timeWords(s.at))"
    }

    private func start(_ s: ScheduledSession) {
        host.prepare(s)
        navigator.start(.player)
    }
}

extension Fig {
    /// The session's first exercise: the first block of its main part, else its warm-up's first move.
    static func id(for plan: SessionPlan) -> String {
        if let b = plan.groups.first?.blocks.first {
            if let move = b.moves.first { return id(forMove: move.variant) }
            return id(for: b)
        }
        if let b = plan.warmup.first { return b.moves.first.map { id(forMove: $0.variant) } ?? id(for: b) }
        return "generic"
    }
}

/// One day of this week in the strip: its sessions done, planned or missed.
struct StripDay: Identifiable {
    enum Mark { case none, planned, done, missed }
    let day: DayKey
    let mark: Mark
    let words: String
    var id: String { day.text }
}

extension JournalModel {
    /// Why today's session is lighter than the plan's; nil when it is not.
    func eased(_ s: ScheduledSession) -> String? {
        s.swappedFrom == nil ? nil : readiness.reasons.first.map { "Eased. \($0)" }
    }

    /// Monday to Sunday of this week, each with what its sessions came to; a day with one left is not done yet.
    func stripDays() -> [StripDay] {
        let monday = today.monday
        let scheduled = scheduled(count: today.days(to: monday.adding(days: 7)))
        let status = ledgerStatus
        return (0..<7).map { i in
            let day = monday.adding(days: i)
            let logs = sessionLogs.filter { doneOn($0) == day && $0.outcome != .skipped }
            let planned = scheduled.filter { days.day(containing: $0.at) == day }
            let missed = status.filter { $0.key.day == day.text && [.owed, .missed, .writtenOff].contains($0.value) }
            let mark: StripDay.Mark
            var words: [String] = []
            if !logs.isEmpty || !planned.isEmpty {
                mark = planned.isEmpty ? .done : .planned
                words = logs.map { "\(sessionTitle($0)) \($0.outcome == .partial ? "part done" : "done")" } + planned.map(\.plan.title)
            } else if !missed.isEmpty {
                mark = .missed
                words = [day < today ? "missed" : "skipped"]
            } else {
                mark = .none
                words = ["rest"]
            }
            return StripDay(day: day, mark: mark, words: "\(dayWords(day)), \(words.joined(separator: ", "))")
        }
    }
}

/// This week, a day a column: filled for done, a ring for planned, a struck ring for missed. Opens the plan.
struct WeekStrip: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look
    private let mark: CGFloat = 26

    var body: some View {
        let days = journal.stripDays()
        Button {
            navigator.open(.trainingPlan)
        } label: {
            VStack(alignment: .leading, spacing: Space.s) {
                SectionHead("This week", value: journal.trainingHeadline?.title)
                HStack(spacing: 0) {
                    ForEach(days) { d in column(d).frame(maxWidth: .infinity) }
                }
            }
            .padding(Space.m)
            .card(.tile)
        }
        .buttonStyle(SkinPress(.card))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("This week. " + days.map(\.words).joined(separator: "; "))
        .accessibilityHint("Opens the plan")
    }

    private func column(_ d: StripDay) -> some View {
        let isToday = d.day == journal.today
        return VStack(spacing: Space.xs) {
            Text(letter(d.day)).type(TypeScale.label, isToday ? .text : .muted)
            let shape = look.dot
            ZStack {
                switch d.mark {
                case .done: shape.fill(look.train.leaf.fill.color)
                case .planned:
                    shape.stroke(isToday ? look.train.flare.fill.color : look.palette.outline.color, lineWidth: isToday ? 2.5 : 1.5)
                case .missed:
                    shape.stroke(look.train.sun.fill.color, style: StrokeStyle(lineWidth: 2, dash: [3, 3]))
                case .none: shape.fill(look.palette.line.color).frame(width: 6, height: 6)
                }
            }
            .frame(width: mark, height: mark)
        }
        .padding(.vertical, Space.xs)
        .frame(minHeight: Sizes.hitTarget)
    }

    private func letter(_ day: DayKey) -> String {
        var style = Date.FormatStyle(locale: journal.locale, timeZone: journal.timeZone).weekday(.narrow)
        style.calendar = Calendar(identifier: .gregorian)
        return journal.days.start(of: day).addingTimeInterval(12 * 3600).formatted(style)
    }
}

/// Minutes trained in each of the last eight weeks, this week last; opens Progress.
struct WeekMinutes: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        let weeks = journal.minutesByWeek(8)
        Button {
            navigator.open(.trainingProgress)
        } label: {
            VStack(alignment: .leading, spacing: Space.s) {
                SectionHead("Minutes a week", value: journal.minutesWords(weeks.last ?? 0) + " this week")
                MinuteBars(values: weeks).frame(height: 64)
            }
            .padding(Space.m)
            .card(.tile)
        }
        .buttonStyle(SkinPress(.card))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "Progress, \(journal.minutesWords(weeks.last ?? 0)) this week, \(journal.minutesWords(weeks.dropLast().last ?? 0)) last week")
        .accessibilityHint("Opens Progress")
    }
}

extension JournalModel {
    /// Minutes done in each of the last `count` weeks, Monday to Sunday, this week last.
    func minutesByWeek(_ count: Int, in logs: [SessionLog]? = nil) -> [Int] {
        let monday = today.monday
        var out = Array(repeating: 0, count: count)
        for log in logs ?? sessionLogs where log.outcome != .skipped {
            let day = doneDay(log, days: days, today: today)
            let back = day.days(to: monday)
            let index = count - 1 - Int((Double(back) / 7).rounded(.up))
            if out.indices.contains(index) { out[index] += countedMinutes(log) }
        }
        return out
    }
}

/// A section's small caps title, a value on the right, and a chevron when the section leads on.
struct SectionHead: View {
    let title: String
    let value: String?
    @Environment(\.look) private var look

    init(_ title: String, value: String? = nil) {
        self.title = title
        self.value = value
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
            SectionHeading(title)
            Spacer(minLength: Space.s)
            if let value { Text(value).type(TypeScale.body, .muted) }
            Chevron()
        }
    }
}

/// LinkRow's chevron, for rows and heads that lead on.
struct Chevron: View {
    @Environment(\.look) private var look

    var body: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(look.palette.muted.color)
            .accessibilityHidden(true)
    }
}

/// A way on from a place, as a row of its card: body text and a chevron.
struct QuietRow: View {
    let title: String
    let action: () -> Void

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.s) {
                Text(title).type(TypeScale.bodyL).multilineTextAlignment(.leading)
                Spacer(minLength: Space.s)
                Chevron()
            }
            .padding(.vertical, Space.s)
            .frame(maxWidth: .infinity, minHeight: Sizes.hitTarget, alignment: .leading)
            .contentShape(Rectangle())
        }
        .rowPress()
    }
}

/// Today's plan changes, the person's and the coach's, each with Undo until midnight. Undo shows only while no
/// later change has touched what it would put back.
struct ChangedToday: View {
    /// The timeline's minute, so the list is read again as midnight passes.
    let minute: Date
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look
    @State private var busy = false

    var body: some View {
        let changes = journal.changedToday(now: journal.clock())
        if !changes.isEmpty {
            let state = journal.coachState
            VStack(alignment: .leading, spacing: 0) {
                SectionHeading("Changed today")
                    .padding(.bottom, Space.s)
                ForEach(changes, id: \.id) { token in
                    AdaptiveRow(spacing: Space.s) {
                        Text(token.summary).type(TypeScale.body).multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if token.stillAsLeft(state) {
                            QuietButton("Undo") { undo(token) }.disabled(busy)
                        }
                    }
                    .padding(.vertical, Space.xs)
                    .frame(minHeight: ChoiceRow.height)
                    .overlay(alignment: .bottom) { Rectangle().fill(look.palette.line.color).frame(height: 1) }
                }
            }
            .padding(.top, Space.xxl)
        }
    }

    private func undo(_ token: UndoToken) {
        guard !busy else { return }
        busy = true
        Task {
            await journal.undoPlanChange(token)
            busy = false
        }
    }
}

/// Today's session as a walk-through page: Start, or put it away until tomorrow.
struct TodaysSessionPage: View {
    let need: Need
    let done: () -> Void
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(SessionHost.self) private var host
    @Environment(\.walkThroughStep) private var step

    var body: some View {
        let session = journal.scheduled(count: 1).first { ($0.ref ?? $0.plan.key) == need.id.subject }
        let eased = session.flatMap(journal.eased)
        FlowPage(
            session.map { "\($0.plan.title), \($0.plan.minutes) min" } ?? need.title,
            eyebrow: session.map { "Today, \(journal.timeWords($0.at))" }, lead: eased,
            page: step?.page ?? 0, of: step?.pages ?? 1, back: step?.back, leave: WalkThroughStep.leave(step, done: done),
            primary: session.map { s in FlowAction("Start") { start(s) } },
            secondary: FlowAction("Not today") {
                journal.putAway(need, until: journal.days.start(of: journal.today.adding(days: 1)))
                done()
            }
        ) {
            if let session {
                ExerciseFigure(figure: Fig.id(for: session.plan)).frame(maxWidth: .infinity).frame(height: TrainingHero.stage)
            }
        }
    }

    private func start(_ s: ScheduledSession) {
        host.prepare(s)
        done()
        navigator.start(.player)
    }
}
