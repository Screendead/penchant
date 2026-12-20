import Actions
import Engine
import Kit
import Store
import SwiftUI

/// The Training place: today's session or the next one, Start, then rows.
struct TrainingScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(SessionHost.self) private var host

    var body: some View {
        let upcoming = journal.scheduled()
        let next = upcoming.first
        let today = journal.today
        VStack(spacing: 0) {
            HStack {
                Text("Training")
                    .type(TypeScale.label, .muted)
                Spacer()
            }
            .frame(minHeight: Sizes.hitTarget)
            .padding(.horizontal, Space.gutter)
            .padding(.top, Space.xs)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if journal.trainingProfile == nil {
                        Text("No plan yet").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
                            .padding(.top, Space.l)
                        PrimaryButton("Set up training") { navigator.start(.trainingSetup) }.padding(.top, Space.xxl)
                    } else if let next {
                        let onToday = journal.days.day(containing: next.at) == today
                        Text(when(next, onToday: onToday)).type(TrainType.eyebrow, .muted).textCase(.uppercase)
                            .padding(.top, Space.l)
                        Text("\(next.plan.title), \(next.plan.minutes) min")
                            .type(TypeScale.displayXL)
                            .accessibilityAddTraits(.isHeader)
                            .padding(.top, Space.s)
                        if onToday, next.swappedFrom != nil, let reason = journal.readiness.reasons.first {
                            Text("Eased. \(reason)").type(TypeScale.body, .muted).padding(.top, Space.s)
                        }
                        if onToday {
                            PrimaryButton("Start") { start(next) }.padding(.top, Space.xxl)
                        }
                    } else {
                        Text("Nothing planned this week").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
                            .padding(.top, Space.l)
                    }
                    if journal.trainingProfile != nil {
                        chips.padding(.top, Space.xl)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        if journal.trainingProfile != nil {
                            LinkRow("This week", value: journal.trainingHeadline?.title) { navigator.open(.trainingPlan) }
                            LinkRow("Progress") { navigator.open(.trainingProgress) }
                        }
                        LinkRow("Training settings") { navigator.open(.trainingSettings) }
                    }
                    .padding(.top, Space.xl)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Space.gutter)
                .padding(.bottom, Space.m)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .ground()
    }

    private var chips: some View {
        let week = WeekCount(journal)
        let owed = journal.owedSessions.count
        return AdaptiveRow(spacing: Space.s) {
            if week.planned > 0 { Chip("\(week.done) of \(week.planned) this week") }
            if owed > 0 { Chip("\(owed) owed") }
        }
    }

    private func when(_ s: ScheduledSession, onToday: Bool) -> String {
        let time = journal.timeWords(s.at)
        return onToday ? "Today, \(time)" : "\(journal.dayWords(journal.days.day(containing: s.at))), \(time)"
    }

    private func start(_ s: ScheduledSession) {
        try? host.start(s.plan, ref: SessionRef.parse(s.ref.map(JSONValue.string)), from: .phone)
        navigator.start(.player)
    }
}

/// This week's sessions done against those planned: logged, still to come, and closed without being kept.
struct WeekCount {
    let done: Int
    let planned: Int

    @MainActor init(_ journal: JournalModel) {
        let monday = journal.today.monday
        let days = Set((0..<7).map { monday.adding(days: $0).text })
        let logs = journal.sessionLogs.filter { days.contains($0.plannedFor) && $0.outcome != .skipped }
        let toCome = journal.scheduled().filter { days.contains(journal.days.day(containing: $0.at).text) }
        let unkept = journal.ledgerStatus.filter { days.contains($0.key.day) && ![.kept, .partial].contains($0.value) }
        done = logs.count
        planned = logs.count + toCome.count + unkept.count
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
                if let entered = headline.enteredAt {
                    Text("Entered at programme week \(entered), from your level")
                        .type(TypeScale.label, .muted).padding(.top, Space.xs)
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
                LinkRow("Change something") { navigator.show(.coach) }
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
        .padding(.vertical, Space.m)
        .frame(maxWidth: .infinity, minHeight: ChoiceRow.height, alignment: .leading)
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
