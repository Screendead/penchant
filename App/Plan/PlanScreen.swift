import Actions
import Engine
import Kit
import Store
import SwiftUI

/// The plan: how far along it is, two weeks as marks, then the sessions of those weeks, each with its exercise.
struct PlanScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    /// The day whose sessions are shown; nil shows every one still to do.
    @State private var picked: DayKey?

    var body: some View {
        let monday = journal.today.monday
        let days = (0..<14).map { monday.adding(days: $0) }
        let sessions = journal.planSessions(days)
        Page("Training", back: navigator.back) {
            QuietButton("Ask the coach", ink: .text) { navigator.openCoach(.typing) }
                .lineLimit(1).fixedSize().dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        } content: {
            if let headline = journal.trainingHeadline {
                Text(headline.title).type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
                PlanWeeks(headline: headline).padding(.top, Space.s)
                MoveUp()
            } else {
                Text("No plan yet").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            }
            PlanStrip(days: days, sessions: sessions, picked: $picked).padding(.top, Space.xl)
            list(sessions)
            YouSaid()
            MovementSnacks()
            TimelineView(.everyMinute) { t in ChangedToday(minute: t.date) }
            AddButton("Add a session") { navigator.start(.addSession) }.padding(.top, Space.s)
        }
        .changes(on: picked)
    }

    @ViewBuilder private func list(_ sessions: [PlanSession]) -> some View {
        let next = journal.today.monday.adding(days: 7)
        if let picked {
            section(journal.dayWords(picked), sessions.filter { $0.day == picked }, empty: "Rest day")
        } else {
            section("This week", sessions.filter { $0.day < next && ($0.mark != .done || $0.day == journal.today) }, empty: "Nothing left this week")
            section("Next week", sessions.filter { $0.day >= next }, empty: "Nothing planned")
        }
    }

    private func section(_ title: String, _ sessions: [PlanSession], empty: String) -> some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            GroupLabel(title)
            if sessions.isEmpty { Text(empty).type(TypeScale.bodyL, .muted).padding(.vertical, Space.xs) }
            ForEach(sessions) { s in PlanSessionRow(session: s) }
        }
        .padding(.top, Space.xl)
    }
}

/// One session of the fortnight, done, missed or to come.
struct PlanSession: Identifiable {
    let id: String
    let day: DayKey
    let title: String
    /// Its day, and the time when it has one: what the row says and the day's own mark leaves out.
    let when: String
    let detail: String
    let mark: DayMarks.Mark
    let figure: String
    let opens: Opens?
    /// The session as served, for its strip.
    var plan: SessionPlan? = nil

    enum Opens { case log(String), planned(String) }
}

extension JournalModel {
    /// Every session on `days`, in order; none before the plan started.
    func planSessions(_ days: [DayKey]) -> [PlanSession] {
        guard let profile = trainingProfile, let last = days.last else { return [] }
        let began = self.days.day(containing: Date(timeIntervalSince1970: Double(profile.weekSetAtMs) / 1000))
        let shown = Set(days.filter { $0 >= began }.map(\.text))
        let when = { (day: DayKey) in day == self.today ? "Today" : self.dayWords(day) }
        var out: [PlanSession] = []
        for log in sessionLogs where log.outcome != .skipped {
            let day = doneOn(log)
            guard shown.contains(day.text) else { continue }
            out.append(
                PlanSession(
                    id: "log-\(log.id)", day: day, title: sessionTitle(log),
                    when: when(day),
                    detail: [log.outcome == .done ? "done" : "part done", minutesWords(countedMinutes(log))].joined(separator: ", "),
                    mark: .done, figure: log.served?.spec.groups.first?.steps.first.map { Fig.id(forMove: $0.variant) } ?? "generic",
                    opens: .log(log.id), plan: log.served.map(planFromSnapshot)))
        }
        for (ref, status) in ledgerStatus where shown.contains(ref.day) && ![.kept, .partial].contains(status) {
            let spec = coachState.ledger.first { $0.ref == ref }?.snapshot?.spec
            out.append(
                PlanSession(
                    id: "ledger-\(ref)", day: DayKey(parsing: ref.day)!, title: spec?.title ?? "Session",
                    when: when(DayKey(parsing: ref.day)!), detail: Self.words(status),
                    mark: status == .madeUp ? .done : .missed,
                    figure: spec?.groups.first?.steps.first.map { Fig.id(forMove: $0.variant) } ?? "generic",
                    opens: spec == nil ? nil : .planned("\(ref)"), plan: coachState.ledger.first { $0.ref == ref }?.snapshot.map(planFromSnapshot)))
        }
        for s in scheduled(count: today.days(to: last) + 1) {
            let day = self.days.day(containing: s.at)
            guard shown.contains(day.text) else { continue }
            out.append(
                PlanSession(
                    id: "plan-\(s.ref ?? s.plan.key)", day: day, title: s.plan.title,
                    when: "\(when(day)) \(timeWords(s.at))", detail: "\(s.plan.minutes) min",
                    mark: day == today ? .now : .ahead, figure: Fig.id(for: s.plan), opens: s.ref.map(PlanSession.Opens.planned),
                    plan: s.plan))
        }
        return out.sorted { $0.day < $1.day }
    }

    private static func words(_ status: EntryStatus) -> String {
        switch status {
        case .kept: "done"
        case .partial: "part done"
        case .excused: "excused"
        case .madeUp: "made up"
        case .writtenOff: "let go"
        case .owed: "owed"
        case .missed: "skipped"
        }
    }
}

/// The plan's weeks as one bar in pieces, this one lit, with what it is now at the left and what it builds to at the
/// right.
private struct PlanWeeks: View {
    let headline: PlanHeadline
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            if headline.of > 0 {
                HStack(spacing: Space.xxs) {
                    ForEach(1...headline.of, id: \.self) { week in
                        RoundedRectangle(cornerRadius: look.corner(3))
                            .fill(week <= headline.week ? look.palette.accent.color : look.palette.line.color)
                            .opacity(week < headline.week ? 0.45 : 1)
                            .frame(height: Space.xs - 2)
                    }
                }
                .accessibilityHidden(true)
            }
            AdaptiveRow(spacing: Space.m) {
                Text(headline.line).type(TypeScale.label)
                Spacer(minLength: 0)
                if let end { Text(end).type(TypeScale.bodyS, .muted) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var end: String? { headline.nextTest.map { "Re-test \(journal.dayWords($0))" } ?? headline.reaches }
}

/// Two weeks, a day a column: filled for done, a ring for to come, struck for missed. A tap on a day shows its
/// sessions; again shows them all.
private struct PlanStrip: View {
    let days: [DayKey]
    let sessions: [PlanSession]
    @Binding var picked: DayKey?
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    var body: some View {
        VStack(spacing: Space.xs) {
            HStack(spacing: 0) {
                ForEach(MiniBars.weekdays.indices, id: \.self) { i in
                    Text(MiniBars.weekdays[i]).type(TypeScale.bodyS, .muted).frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
            ForEach(0..<2, id: \.self) { week in
                HStack(spacing: 0) { ForEach(days[week * 7..<week * 7 + 7], id: \.self) { column($0) } }
            }
        }
        .padding(.vertical, Space.s)
        .padding(.horizontal, Space.xs)
        .card(.tile)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func column(_ day: DayKey) -> some View {
        let mine = sessions.filter { $0.day == day }
        let mark = mine.contains { $0.mark == .now } ? .now : mine.first?.mark
        let today = day == journal.today
        return Button { picked = picked == day ? nil : day } label: {
            ZStack {
                if let mark {
                    DayMark(mark: mark, size: 36, training: true)
                    Text("\(day.day)").type(TypeScale.label, mark == .done ? .onAccent : .text)
                } else {
                    Text("\(day.day)").type(TypeScale.body, today ? .text : .muted)
                }
            }
            .frame(maxWidth: .infinity, minHeight: Sizes.hitTarget)
            .background {
                if picked == day { RoundedRectangle(cornerRadius: look.corner(Space.s)).fill(look.palette.surface2.color) }
            }
            .overlay(alignment: .bottom) {
                if today { Rectangle().fill(look.palette.text.color).frame(width: Space.m, height: 2) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(SkinPress(.card))
        .accessibilityLabel(
            "\(journal.dayWords(day)), \(mine.isEmpty ? "rest" : mine.map { "\($0.title), \($0.detail)" }.joined(separator: "; "))")
        .accessibilityIdentifier(today ? "plan.today" : "plan.\(day.text)")
    }
}

/// One week on in the programme, for a plan that is too easy.
private struct MoveUp: View {
    @Environment(JournalModel.self) private var journal
    @State private var moved: Int?
    @State private var busy = false

    var body: some View {
        if let moved {
            Text("Moved to week \(moved).").type(TypeScale.label).padding(.top, Space.xs)
        } else if journal.coachState.block == nil, let week = journal.programmeWeek, week < TrainingProfile.programmeWeeks {
            QuietButton("Too easy? Move up a week", ink: .text) {
                busy = true
                Task {
                    if await journal.run(TrainingSetStartWeek.self, .init(week: Int64(week + 1)), confirmed: true)?.outcome == .applied { moved = week + 1 }
                    busy = false
                }
            }
            .disabled(busy)
        }
    }
}

/// The two-minute walks to spread through the day, and the week's stair climbs.
private struct MovementSnacks: View {
    @Environment(JournalModel.self) private var journal
    @Environment(SessionHost.self) private var host
    @Environment(Navigator.self) private var navigator

    var body: some View {
        if let week = journal.programmeWeek {
            let walks = snacksPerDay(week)
            VStack(alignment: .leading, spacing: Space.xs) {
                GroupLabel("Movement snacks, every day")
                HStack(spacing: Space.m) {
                    ExerciseFigure(figure: "walk", animate: false).frame(width: 64, height: 56)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("\(walks) two-minute \(walks == 1 ? "walk" : "walks") through the day, at any easy pace.").type(TypeScale.bodyL)
                        if let stairs = stairSnacks(week) {
                            Text("And \(stairs.perDay) brisk stair \(stairs.perDay == 1 ? "climb" : "climbs") a day, on \(stairs.days) days this week: three flights each.")
                                .type(TypeScale.body, .muted)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                if host.run == nil {
                    SecondaryPill("Walk now", says: "Start a two-minute walk") {
                        host.prepare(snackSession(), ref: nil)
                        navigator.start(.player)
                    }
                }
            }
            .padding(.top, Space.xl)
        }
    }
}

private struct PlanSessionRow: View {
    let session: PlanSession
    @Environment(Navigator.self) private var navigator

    var body: some View {
        Button {
            switch session.opens {
            case .log(let id)?: navigator.open(.sessionLog(id: id))
            case .planned(let ref)?: navigator.start(.plannedSession(ref: ref))
            case nil: break
            }
        } label: {
            HStack(spacing: Space.m) {
                ExerciseFigure(figure: session.figure, animate: false).frame(width: 64, height: 56)
                    .opacity(session.mark == .missed ? 0.4 : 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text(session.title).type(TypeScale.rowTitle).multilineTextAlignment(.leading)
                    Text("\(session.when), \(session.detail)").type(TypeScale.body, .muted).multilineTextAlignment(.leading)
                    if let plan = session.plan { StepStrip(plan: plan, height: 6).padding(.top, Space.xxs).opacity(session.mark == .missed ? 0.4 : 1) }
                }
                Spacer(minLength: 0)
                if session.opens != nil { Chevron() }
            }
            .padding(.horizontal, Space.m)
            .padding(.vertical, Space.xs)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(.tile)
        }
        .buttonStyle(SkinPress(.linkRow))
        .disabled(session.opens == nil)
        .accessibilityElement(children: .combine)
    }
}
