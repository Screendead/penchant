import Actions
import Engine
import Kit
import Store
import SwiftUI

extension JournalModel {
    /// What the plan and session actions read beyond the coach state: the table's sessions, the menu and the kit,
    /// what a miss costs, and which sessions are logged.
    func planContext(_ ctx: inout ActionContext) {
        var table: [String: [CoachState.PlannedSession]] = [:]
        if let profile = trainingProfile {
            let served = upcoming(profile: profile, logs: sessionLogs, now: clock(), count: 21, days: days)
            for s in served {
                guard let ref = SessionRef.parse(s.ref.map(JSONValue.string)), let snapshot = snapshotOf(s.plan) else {
                    continue
                }
                table[ref.day, default: []].append(.new(ref: ref, snapshot: snapshot))
            }
        }
        let served = table
        ctx.tableSessions = { served[$0.text] ?? [] }
        let kit = Set(trainingProfile?.equipment ?? [])
        ctx.planMenu = { id in
            menuExercise(id, kit: kit).map {
                PlanMenuItem(name: $0.name, variantClass: $0.variantClass, strength: $0.strength, perSide: $0.perSide)
            }
        }
        let loads = kitLoads(trainingProfile?.kit)
        let held = Dictionary(uniqueKeysWithValues: loads.isEmpty ? [] : wholeMenu().map { ($0.exercise.id, $0.load) })
        ctx.kitMakes = { variant, kg in
            guard let kind = held[variant] ?? nil, let list = loads[kind] else { return true }
            return list.contains { abs($0 - kg) < 0.005 }
        }
        let week = trainingHeadline?.programmeWeek ?? 1
        ctx.strengthSession = { strengthSession($0, week: week, kit: kit) }
        // Light and full misses differ only in the standing number, which this build never shows.
        ctx.missCost = missCost == .none ? .none : .full
        let logged = Set(sessionLogs.flatMap { [$0.ref, $0.makesUp].compactMap { $0 } })
        ctx.loggedRefs = { logged }
    }

    var missCost: MissCost {
        var answers: [String: IntakeAnswer] = [:]
        for (id, a) in appState.intake.answers {
            answers[id] = IntakeAnswer(choices: a.choices, yes: a.yes, skipped: a.skipped)
        }
        return missCostFor(answers)
    }

    /// The plan changes made today, by the person or the coach, that Undo can still take back, newest first.
    func changedToday(now: Date) -> [UndoToken] {
        _ = planUndos
        return runner.shelf.planTokens(now: now)
    }

    /// The strength exercises the kit allows.
    var addableStrength: [MenuExercise] { strengthMenu(kit: Set(trainingProfile?.equipment ?? [])) }

    /// The session `ref` names in the next two weeks, as served.
    func plannedSession(_ ref: String) -> (ScheduledSession, SessionSpec)? {
        guard let s = scheduled(count: 14).first(where: { $0.ref == ref }), let snapshot = snapshotOf(s.plan) else {
            return nil
        }
        return (s, snapshot.spec)
    }

    /// A session of a closed day, as it was served, and how it stands.
    func closedSession(_ ref: String) -> (plan: SessionPlan, day: DayKey, status: EntryStatus)? {
        guard let entry = coachState.ledger.first(where: { $0.ref.description == ref }), let snapshot = entry.snapshot,
            let day = DayKey(parsing: entry.ref.day), let status = ledgerStatus[entry.ref]
        else { return nil }
        return (planFromSnapshot(snapshot), day, status)
    }

    /// The session owed the longest that can still be done as it was served.
    var owedFirst: String? {
        let status = ledgerStatus
        return coachState.ledger.filter { status[$0.ref] == .owed && $0.snapshot != nil }.min { ($0.ref.day, $0.ref.ordinal) < ($1.ref.day, $1.ref.ordinal) }?
            .ref.description
    }

    /// Logs a session done away from the player; its id, or nil when it would not save.
    func logDone(_ plan: SessionPlan, day: DayKey, ref: String?, makesUp: String? = nil, _ outcome: SessionOutcome) async -> String? {
        let log = SessionLog(
            id: UUID().uuidString, sessionKey: plan.key, plannedFor: day.text, outcome: outcome,
            loggedAtMs: Int64(clock().timeIntervalSince1970 * 1000), zone: timeZone.identifier, served: snapshotOf(plan),
            ref: makesUp == nil ? ref : nil, makesUp: makesUp)
        return await run(SessionEnd.self, .init(log))?.outcome == .applied ? log.id : nil
    }
}

/// A planned session's page: what it is and when, then Start, or a short flow to move it, skip it, do it today,
/// swap an exercise or change a step.
struct PlannedSessionFlow: View {
    let ref: String
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(SessionHost.self) private var host

    enum Step: Hashable {
        case session, done, move, skip, swapWhich, swapFor(step: Int), changeWhich, change(step: Int)
    }

    @State private var step: Step

    /// `at` opens on a later page: how much of it was done.
    init(ref: String, at step: Step = .session) {
        self.ref = ref
        _step = State(initialValue: step)
    }

    @State private var amount: Double = 0
    @State private var busy = false
    /// As the page opened: skipping or moving takes the session out of the plan a moment before the page closes.
    @State private var opened: (ScheduledSession, SessionSpec)?

    var body: some View {
        if let (s, spec) = journal.plannedSession(ref) ?? opened {
            FlowSteps(step) { page($0, s, spec) }.onAppear { opened = journal.plannedSession(ref) }
        } else if let closed = journal.closedSession(ref) {
            FlowSteps(step) { page in
                if page == .done {
                    outcomes(closed.plan, day: closed.day, makesUp: ref)
                } else {
                    closedPage(closed.plan, closed.day, closed.status)
                }
            }
        } else {
            FlowPage("This session isn't in your plan any more", leave: FlowAction("Close") { navigator.endFlow() })
        }
    }

    private var close: FlowAction { FlowAction("Close") { navigator.endFlow() } }
    private func back(to s: Step) -> () -> Void { { step = s } }

    @ViewBuilder private func page(_ step: Step, _ s: ScheduledSession, _ spec: SessionSpec) -> some View {
        let day = journal.days.day(containing: s.at)
        let today = day == journal.today
        switch step {
        case .session:
            FlowPage(
                "\(spec.title), \(s.plan.minutes) min", eyebrow: "\(when(day)), \(journal.timeWords(s.at))", lead: journal.eased(s),
                leave: close,
                primary: today && host.run == nil ? FlowAction("Start") { start(s) } : nil,
                secondary: host.run != nil ? nil
                    : today ? FlowAction("Log it without the player", ink: .text) { self.step = .done }
                    : FlowAction("Do it today", ink: .text) { run(SessionDoToday.self, .init(session: ref)) }
            ) {
                VStack(alignment: .leading, spacing: 0) {
                    whole(s.plan, stop: true)
                    VStack(spacing: 0) {
                        LinkRow("Move it") { self.step = .move }
                        LinkRow("Skip it") { self.step = .skip }
                        if spec.steps.contains(where: { !swaps($0).isEmpty }) { LinkRow("Swap an exercise") { self.step = .swapWhich } }
                        LinkRow("Change a step") { self.step = .changeWhich }
                    }
                    .padding(.top, Space.xl)
                }
            }
        case .done: outcomes(s.plan, day: day, makesUp: nil)
        case .move:
            FlowPage("Move it to which day?", back: back(to: .session), leave: close) {
                VStack(spacing: ChoiceRow.gap) {
                    ForEach(0..<7, id: \.self) { i in
                        let to = journal.today.adding(days: i)
                        if to != day {
                            ChoiceRow(when(to)) { run(SessionMove.self, .init(session: ref, to: to.text)) }
                        }
                    }
                }
            }
        case .skip:
            FlowPage("Skip \(spec.title)?", back: back(to: .session), leave: close) {
                VStack(spacing: ChoiceRow.gap) {
                    if journal.missCost != .none {
                        ChoiceRow("Skip it and owe it") {
                            run(SessionSkip.self, .init(session: ref, owed: true, why: "Skipped from the plan"))
                        }
                    }
                    ChoiceRow(journal.missCost != .none ? "I'm ill, away or hurt" : "Skip it") {
                        run(SessionSkip.self, .init(session: ref, owed: false, why: "Ill, away or hurt"))
                    }
                }
            }
        case .swapWhich:
            FlowPage("Swap which exercise?", back: back(to: .session), leave: close) {
                VStack(spacing: ChoiceRow.gap) {
                    ForEach(Array(spec.steps.enumerated()), id: \.offset) { i, x in
                        if !swaps(x).isEmpty { ChoiceRow(name(x)) { self.step = .swapFor(step: i) } }
                    }
                }
            }
        case .swapFor(let i):
            let x = spec.steps[i]
            FlowPage("Swap \(name(x)) for", back: back(to: .swapWhich), leave: close) {
                VStack(spacing: ChoiceRow.gap) {
                    ForEach(swaps(x), id: \.id) { m in
                        ChoiceRow(m.name) {
                            run(SessionSwapExercise.self, .init(session: ref, from: x.variant, to: m.id))
                        }
                    }
                }
            }
        case .changeWhich:
            FlowPage("Change which step?", back: back(to: .session), leave: close) {
                VStack(spacing: ChoiceRow.gap) {
                    ForEach(Array(spec.steps.enumerated()), id: \.offset) { i, x in
                        ChoiceRow(name(x)) {
                            amount = Double(x.seconds.map { $0 / 60 } ?? x.sets ?? 3)
                            self.step = .change(step: i)
                        }
                    }
                }
            }
        case .change(let i):
            let x = spec.steps[i]
            let timed = x.seconds != nil
            FlowPage(
                name(x), back: back(to: .changeWhich), leave: close,
                primary: FlowAction("Save", enabled: !busy) {
                    let n = Int64(amount.rounded())
                    run(
                        SessionAdjustDose.self,
                        timed
                            ? .init(session: ref, step: Int64(i), seconds: n * 60)
                            : .init(session: ref, step: Int64(i), sets: n))
                }
            ) {
                AmountStepper(value: $amount, unit: timed ? "min" : (amount == 1 ? "set" : "sets"), in: timed ? 1...240 : 1...6, whole: true)
                    .frame(maxWidth: .infinity)
                    .padding(.top, Space.xxl)
            }
        }
    }

    /// Its strip, why, every part, and the heart rate it stops at.
    private func whole(_ plan: SessionPlan, stop: Bool) -> some View {
        let person = journal.sessionPerson
        let limit = person.hrMax.flatMap { Bounds.stopBpm(plan, hrMax: $0, pregnant: person.pregnant, hrMeds: person.hrMeds) }
        return VStack(alignment: .leading, spacing: Space.l) {
            SessionStrip(plan: plan)
            if let why = plan.why { Text(why).type(TypeScale.bodyL) }
            SessionGlance(plan: plan, person: person, whole: true)
            if stop, let limit { Text("Above \(limit) bpm the session pauses and your coach checks in.").type(TypeScale.body, .muted) }
        }
    }

    private func closedPage(_ plan: SessionPlan, _ day: DayKey, _ status: EntryStatus) -> some View {
        let owed = status == .owed
        return FlowPage(
            "\(plan.title), \(plan.minutes) min", eyebrow: "\(owed ? "Owed from " : "")\(journal.dayWords(day))", leave: close,
            primary: owed && host.run == nil
                ? FlowAction("Make it up") {
                    host.prepare(plan, ref: nil, makesUp: ref)
                    navigator.start(.player)
                } : nil,
            secondary: owed ? FlowAction("Log it without the player", ink: .text) { step = .done } : nil
        ) { whole(plan, stop: owed) }
    }

    /// A session done away from the player: how much of it, then how it went.
    private func outcomes(_ plan: SessionPlan, day: DayKey, makesUp: String?) -> some View {
        FlowPage("How much of \(plan.title) did you do?", back: back(to: .session), leave: close) {
            VStack(spacing: ChoiceRow.gap) {
                ChoiceRow("All of it") { log(plan, day, makesUp, .done) }
                ChoiceRow("Part of it") { log(plan, day, makesUp, .partial) }
                if makesUp == nil { ChoiceRow("Skipped it") { step = .skip } }
            }
        }
    }

    private func log(_ plan: SessionPlan, _ day: DayKey, _ makesUp: String?, _ outcome: SessionOutcome) {
        guard !busy else { return }
        busy = true
        Task {
            if let id = await journal.logDone(plan, day: day, ref: ref, makesUp: makesUp, outcome) { navigator.start(.sessionFeedback(logID: id)) }
            busy = false
        }
    }

    private func swaps(_ x: StepSpec) -> [MenuExercise] {
        menuAlternatives(x.variant, kit: Set(journal.trainingProfile?.equipment ?? []))
    }

    private func name(_ x: StepSpec) -> String {
        x.name ?? menuExercise(x.variant, kit: Set(Equipment.allCases))?.name ?? "A step"
    }

    private func when(_ day: DayKey) -> String {
        let ahead = journal.today.days(to: day)
        if ahead == 0 { return "Today" }
        if ahead == 1 { return "Tomorrow" }
        return journal.dayWords(day)
    }

    private func start(_ s: ScheduledSession) {
        host.prepare(s)
        navigator.start(.player)
    }

    private func run<A: Action>(_ a: A.Type, _ input: A.Input) {
        guard !busy else { return }
        busy = true
        Task {
            let receipt = await journal.run(a, input, confirmed: true)
            busy = false
            if receipt?.outcome == .applied { navigator.endFlow() }
        }
    }
}

/// A walk, a run, a stretch or a strength exercise on a day, with or without a plan: what, which day, and for a
/// quick session how long.
struct AddSessionFlow: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    @State private var page = 0
    @State private var activity: String?
    @State private var strength = false
    @State private var day: DayKey?
    @State private var minutes: Double = 30
    @State private var busy = false

    var body: some View {
        let close = FlowAction("Close") { navigator.endFlow() }
        let pages = strength ? 2 : 3
        FlowSteps(page) { shown in
            switch shown {
            case 0:
                FlowPage("Add what?", page: 0, of: pages, leave: close) {
                    VStack(alignment: .leading, spacing: ChoiceRow.gap) {
                        ForEach(SessionAdd.activities, id: \.id) { a in
                            ChoiceRow(a.title, selected: activity == a.id) { pick(a.id, strength: false) }
                        }
                        let lifts = journal.addableStrength
                        if !lifts.isEmpty {
                            Text("Strength").type(TrainType.eyebrow, .muted).textCase(.uppercase)
                                .padding(.top, Space.l)
                            ForEach(lifts, id: \.id) { m in
                                ChoiceRow(m.name, selected: activity == m.id) { pick(m.id, strength: true) }
                            }
                        }
                    }
                }
            case 1:
                FlowPage("Which day?", page: 1, of: pages, back: { page = 0 }, leave: close) {
                    VStack(spacing: ChoiceRow.gap) {
                        ForEach(0..<7, id: \.self) { i in
                            let d = journal.today.adding(days: i)
                            ChoiceRow(i == 0 ? "Today" : i == 1 ? "Tomorrow" : journal.dayWords(d), selected: day == d) {
                                day = d
                                if strength { add() } else { page = 2 }
                            }
                        }
                    }
                }
            default:
                FlowPage(
                    "How long?", page: 2, of: 3, back: { page = 1 }, leave: close,
                    primary: FlowAction("Add", enabled: !busy) { add() }
                ) {
                    AmountStepper(value: $minutes, unit: "min", in: 5...240, step: 5, whole: true)
                        .frame(maxWidth: .infinity)
                        .padding(.top, Space.xxl)
                }
        }
        }
    }

    private func pick(_ id: String, strength: Bool) {
        activity = id
        self.strength = strength
        page = 1
    }

    private func add() {
        guard let activity, let day, !busy else { return }
        busy = true
        Task {
            let receipt = await journal.run(
                SessionAdd.self,
                .init(day: day.text, activity: activity, minutes: strength ? nil : Int64(minutes.rounded())))
            busy = false
            if receipt?.outcome == .applied { navigator.endFlow() }
        }
    }
}
