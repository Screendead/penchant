import Actions
import Engine
import Kit
import Store
import SwiftUI

/// The Training place: today's session as a figure doing it with Start, else the rest day and what is next; then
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
                        WeekStrip().padding(.top, Space.xxxl)
                        if journal.minutesByWeek(8).contains(where: { $0 > 0 }) {
                            WeekMinutes().padding(.top, Space.xxl)
                        }
                    }
                    QuietRow("Training settings") { navigator.open(.trainingSettings) }
                        .padding(.top, Space.xxl)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Space.gutter)
                .padding(.bottom, Space.l)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .ground()
    }
}

/// The top of Training: a figure doing the session's first exercise above its name, length and Start.
struct TrainingHero: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(SessionHost.self) private var host

    var body: some View {
        let next = journal.scheduled().first
        let today = journal.today
        let onToday = next.map { journal.days.day(containing: $0.at) == today } ?? false
        VStack(alignment: .leading, spacing: 0) {
            if let run = host.run, !run.finished {
                figure(run.current.map { Fig.id(for: $0.block) } ?? Fig.id(for: run.plan), moving: true)
                Text("Now").type(TrainType.eyebrow, .muted).textCase(.uppercase).padding(.top, Space.l)
                title(run.plan.title)
                PrimaryButton("Open") { navigator.start(.player) }.padding(.top, Space.xl)
            } else if journal.trainingProfile == nil {
                figure("walk", moving: true)
                title("No plan yet").padding(.top, Space.l)
                PrimaryButton("Set up training") { navigator.start(.trainingSetup) }.padding(.top, Space.xl)
            } else if let next, onToday {
                figure(Fig.id(for: next.plan), moving: true)
                Text("Today, \(journal.timeWords(next.at))").type(TrainType.eyebrow, .muted).textCase(.uppercase)
                    .padding(.top, Space.l)
                title("\(next.plan.title), \(next.plan.minutes) min")
                if next.swappedFrom != nil, let reason = journal.readiness.reasons.first {
                    Text("Eased. \(reason)").type(TypeScale.body, .muted).padding(.top, Space.xs)
                }
                PrimaryButton("Start") { start(next) }.padding(.top, Space.xl)
            } else {
                let done = journal.sessionLogs.last { $0.plannedFor == today.text && $0.outcome != .skipped }
                figure(next.map { Fig.id(for: $0.plan) } ?? "breathe", moving: false).opacity(0.55)
                Text("Today").type(TrainType.eyebrow, .muted).textCase(.uppercase).padding(.top, Space.l)
                title(done.map { "\(journal.sessionTitle($0)) done" } ?? "Rest day")
                if let next {
                    Text("Next: \(next.plan.title), \(when(next))").type(TypeScale.bodyL, .muted)
                        .padding(.top, Space.xs)
                        .accessibilityAddTraits(.isButton)
                        .onTapGesture { if let ref = next.ref { navigator.start(.plannedSession(ref: ref)) } }
                }
            }
        }
        .padding(.top, Space.s)
    }

    private func figure(_ id: String, moving: Bool) -> some View {
        ExerciseFigure(figure: id, animate: moving)
            .frame(maxWidth: .infinity)
            .frame(height: Self.stage)
            .id(id)
    }

    /// The figure's box; a drawing, so it keeps its size at every text size.
    static let stage: CGFloat = 220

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
        try? host.start(s.plan, ref: SessionRef.parse(s.ref.map(JSONValue.string)), from: .phone)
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
    /// Monday to Sunday of this week, each with what its sessions came to; a day's best state wins.
    func stripDays() -> [StripDay] {
        let monday = today.monday
        let scheduled = scheduled(count: today.days(to: monday.adding(days: 7)))
        let status = ledgerStatus
        return (0..<7).map { i in
            let day = monday.adding(days: i)
            let logs = sessionLogs.filter { $0.plannedFor == day.text && $0.outcome != .skipped }
            let planned = scheduled.filter { days.day(containing: $0.at) == day }
            let missed = status.filter { $0.key.day == day.text && [.owed, .missed, .writtenOff].contains($0.value) }
            let mark: StripDay.Mark
            var words: [String] = []
            if !logs.isEmpty {
                mark = .done
                words = logs.map { "\(sessionTitle($0)) done" }
            } else if !planned.isEmpty {
                mark = .planned
                words = planned.map(\.plan.title)
            } else if !missed.isEmpty {
                mark = .missed
                words = ["missed"]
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
        let done = days.filter { $0.mark == .done }.count
        let planned = days.filter { $0.mark != .none }.count
        Button {
            navigator.open(.trainingPlan)
        } label: {
            VStack(alignment: .leading, spacing: Space.s) {
                SectionHead("This week", value: journal.trainingHeadline?.title)
                HStack(spacing: 0) {
                    ForEach(days) { d in column(d).frame(maxWidth: .infinity) }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("This week, \(done) of \(planned) done. " + days.map(\.words).joined(separator: "; "))
        .accessibilityHint("Opens the plan")
    }

    private func column(_ d: StripDay) -> some View {
        let isToday = d.day == journal.today
        return VStack(spacing: Space.xs) {
            Text(letter(d.day)).type(TypeScale.label, isToday ? .text : .muted)
            let shape = look.theme.square ? AnyShape(Rectangle()) : AnyShape(Circle())
            ZStack {
                switch d.mark {
                case .done: shape.fill(look.palette.accent.color)
                case .planned:
                    shape.stroke(isToday ? look.palette.accent.color : look.palette.outline.color, lineWidth: isToday ? 2.5 : 1.5)
                case .missed:
                    shape.stroke(look.palette.outline.color, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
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
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
            Text(title).type(TrainType.eyebrow, .muted).textCase(.uppercase)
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

/// A quiet way on at the foot of a place: body text, a chevron, a hairline.
struct QuietRow: View {
    let title: String
    let action: () -> Void
    @Environment(\.look) private var look

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.s) {
                Text(title).type(TypeScale.bodyL)
                Spacer(minLength: Space.s)
                Chevron()
            }
            .frame(maxWidth: .infinity, minHeight: Sizes.hitTarget, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(SkinPress(.linkRow))
        .overlay(alignment: .top) { Rectangle().fill(look.palette.line.color).frame(height: 1) }
    }
}

/// This week a day a row, next week, and what the plan builds to.
struct PlanScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        let headline = journal.trainingHeadline
        let monday = journal.today.monday
        let scheduled = journal.scheduled(count: journal.today.days(to: monday.adding(days: 14)))
        Page("Plan", back: navigator.back) {
            if let headline {
                Text(headline.title).type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
                Text(headline.line).type(TypeScale.bodyL).padding(.top, Space.s)
                if let reaches = headline.reaches {
                    Text("Building to \(reaches)").type(TypeScale.body, .muted).padding(.top, Space.xs)
                }
                if let test = headline.nextTest {
                    Text("Re-test \(journal.dayWords(test))").type(TypeScale.body, .muted).padding(.top, Space.xs)
                }
            } else {
                Text("No plan yet").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            }
            Text("This week").type(TrainType.eyebrow, .muted).textCase(.uppercase).padding(.top, Space.xxl)
            week(from: monday, scheduled: scheduled).padding(.top, Space.s)
            Text("Next week").type(TrainType.eyebrow, .muted).textCase(.uppercase).padding(.top, Space.xxl)
            week(from: monday.adding(days: 7), scheduled: scheduled).padding(.top, Space.s)
            TimelineView(.everyMinute) { t in ChangedToday(minute: t.date) }
            VStack(spacing: 0) {
                LinkRow("Add a session") { navigator.start(.addSession) }
                LinkRow("Change something") { navigator.openCoach(.typing) }
            }
            .padding(.top, Space.xl)
        }
    }

    private func week(from monday: DayKey, scheduled: [ScheduledSession]) -> some View {
        VStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { i in
                let day = monday.adding(days: i)
                PlanDayRow(
                    day: day, rows: rows(on: day, scheduled: scheduled), today: day == journal.today,
                    label: journal.dayWords(day))
            }
        }
    }

    /// A day's sessions with their state; none before the plan started.
    private func rows(on day: DayKey, scheduled: [ScheduledSession]) -> [PlanDayRow.Item] {
        guard let profile = journal.trainingProfile else { return [] }
        if day < journal.days.day(containing: Date(timeIntervalSince1970: Double(profile.weekSetAtMs) / 1000)) { return [] }
        var out: [PlanDayRow.Item] = []
        for log in journal.sessionLogs where log.plannedFor == day.text && log.outcome != .skipped {
            let title = log.served?.spec.title ?? "Session"
            out.append(.init(id: "log-\(log.id)", title: title, state: log.outcome == .done ? "Done" : "Part done") {
                navigator.open(.sessionLog(id: log.id))
            })
        }
        for (ref, status) in journal.ledgerStatus where ref.day == day.text && ![.kept, .partial].contains(status) {
            let title = journal.coachState.ledger.first { $0.ref == ref }?.snapshot?.spec.title ?? "Session"
            out.append(.init(id: "ledger-\(ref)", title: title, state: words(status), action: nil))
        }
        for s in scheduled where journal.days.day(containing: s.at) == day {
            let state = "\(s.plan.minutes) min · \(journal.timeWords(s.at))"
            out.append(.init(id: "plan-\(s.ref ?? s.plan.key)", title: s.plan.title, state: state) {
                if let ref = s.ref { navigator.start(.plannedSession(ref: ref)) }
            })
        }
        return out
    }

    private func words(_ status: EntryStatus) -> String {
        switch status {
        case .kept: "Done"
        case .partial: "Part done"
        case .excused: "Excused"
        case .madeUp: "Made up"
        case .writtenOff: "Written off"
        case .owed: "Owed"
        case .missed: "Skipped"
        }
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
                Text("Changed today").type(TrainType.eyebrow, .muted).textCase(.uppercase)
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

/// One day of the week: its date, then each session and its state.
struct PlanDayRow: View {
    struct Item: Identifiable {
        let id: String
        let title: String
        let state: String
        let action: (() -> Void)?
    }

    let day: DayKey
    let rows: [Item]
    let today: Bool
    let label: String
    @Environment(\.look) private var look

    var body: some View {
        AdaptiveRow(spacing: Space.m) {
            Text(label)
                .type(TypeScale.monoM, today ? .text : .muted)
                .frame(minWidth: 96, alignment: .leading)
            VStack(alignment: .leading, spacing: Space.xs) {
                ForEach(rows) { item in
                    Button {
                        item.action?()
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title).type(TypeScale.rowTitle).multilineTextAlignment(.leading)
                            Text(item.state).type(TypeScale.body, .muted).multilineTextAlignment(.leading)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(item.action == nil)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, rows.isEmpty ? Space.s : Space.m)
        .frame(maxWidth: .infinity, minHeight: rows.isEmpty ? Sizes.hitTarget : ChoiceRow.height, alignment: .leading)
        .overlay(alignment: .bottom) { Rectangle().fill(look.palette.line.color).frame(height: 1) }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(today ? "plan.today" : "plan.\(day.text)")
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
        let eased = session?.swappedFrom != nil ? journal.readiness.reasons.first.map { "Eased. \($0)" } : nil
        FlowPage(
            need.title, lead: eased, page: step?.page ?? 0, of: step?.pages ?? 1, back: step?.back,
            leave: WalkThroughStep.leave(step, done: done),
            primary: session.map { s in FlowAction("Start") { start(s) } },
            secondary: FlowAction("Not today") {
                journal.putAway(need, until: journal.days.start(of: journal.today.adding(days: 1)))
                done()
            })
    }

    private func start(_ s: ScheduledSession) {
        try? host.start(s.plan, ref: SessionRef.parse(s.ref.map(JSONValue.string)), from: .phone)
        done()
        navigator.start(.player)
    }
}

/// A week of the plan in the conversation: the coach's written week, a day a row.
struct PlanPreviewCard: View {
    let weekStart: DayKey
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look

    var body: some View {
        if let week = authoredWeek(for: weekStart, in: journal.coachState.weeks) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Week of \(journal.dayWords(weekStart))").type(TrainType.eyebrow, .muted).textCase(.uppercase)
                ForEach(Array(week.sessions.enumerated()), id: \.offset) { _, s in
                    LinkRow(
                        s.snapshot.spec.title, lead: DayKey(parsing: s.ref.day).map(journal.dayWords),
                        value: "\(s.snapshot.minutes) min", chevron: false
                    ) {}
                    .disabled(true)
                }
                QuietButton("Open the plan") { navigator.show(.training); navigator.open(.trainingPlan) }
                    .padding(.top, Space.s)
            }
            .padding(Space.l)
            .overlay(
                RoundedRectangle(cornerRadius: look.corner(Radius.card)).strokeBorder(look.palette.line.color, lineWidth: 1))
        }
    }
}
