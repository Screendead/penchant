import Actions
import Engine
import Kit
import Store
import SwiftUI

extension JournalModel {
    /// Every session log: an entry whose log has aged out of the window would read as owed, so the record reads the
    /// whole collection.
    func everySessionLog() async -> [SessionLog] {
        await allRecords(.trainingSessions).compactMap(\.sessionLog)
    }

    /// Kilometres of workouts since the plan's record began, from Health; nil where Health cannot say.
    func workoutKm() async -> Double? {
        let state = coachState
        guard let since = state.takenOverAtMs.map({ days.day(containing: Date(timeIntervalSince1970: Double($0) / 1000)) })
            ?? state.ledger.first.flatMap({ DayKey(parsing: $0.ref.day) })
        else { return nil }
        let km = await healthWorkouts?(days.start(of: since)).compactMap(\.km).reduce(0, +) ?? 0
        return km > 0 ? km : nil
    }

    func record(_ logs: [SessionLog], km: Double? = nil) -> RecordReport {
        let state = coachState
        let facts = logs.map { logFact($0, days: days, today: today) } + creditFacts(state, days: days)
        return recordReport(state: state, logs: facts, now: clock(), days: days, workoutKm: km, nameOf: variantName(in: logs))
    }

    /// A variant's name as the sessions that served it called it.
    func variantName(in logs: [SessionLog]) -> (String) -> String {
        let names = variantNames(in: logs)
        return { variantWords($0, names) }
    }

    func variantNames(in logs: [SessionLog]) -> [String: String] {
        var names: [String: String] = [:]
        for l in logs {
            for s in l.served?.spec.steps ?? [] where names[s.variant] == nil {
                if let n = s.name { names[s.variant] = n }
            }
        }
        return names
    }

    func sessionTitle(_ log: SessionLog) -> String { log.served?.spec.title ?? "Session" }

    /// "1 h 12 min", "38 min".
    func minutesWords(_ minutes: Int) -> String {
        minutes >= 60 ? "\(minutes / 60) h \(minutes % 60) min" : "\(minutes) min"
    }

    /// A load in the units the person lifts in.
    func loadWords(_ kg: Double) -> String { SessionWords.load(kg, pounds: trainingProfile?.liftsInPounds == true) }

    /// A session's whole lift, or a change in it, to the nearest unit it is worth reading in.
    func liftedWords(_ kg: Double) -> String {
        let pounds = trainingProfile?.liftsInPounds == true
        return "\(number((pounds ? kg / 0.45359237 : kg).rounded())) \(pounds ? "lb" : "kg")"
    }
}

func variantWords(_ variant: String, _ names: [String: String]) -> String {
    names[variant] ?? variant.replacingOccurrences(of: "-", with: " ").capitalized
}

/// One exercise across every session: its best set each time, by the Epley estimate where sets carry a load.
struct LiftLine: Identifiable {
    let variant: String
    let name: String
    let loaded: Bool
    /// Oldest first.
    let points: [(day: DayKey, value: Double, words: String)]
    var id: String { variant }
}

func liftLines(
    _ logs: [SessionLog], days: DayModel, today: DayKey, pounds: Bool, name: (String) -> String
) -> [LiftLine] {
    var byVariant: [String: [(day: DayKey, value: Double, words: String, loaded: Bool)]] = [:]
    let ordered = logs.filter { $0.outcome != .skipped }
        .map { (log: $0, day: doneDay($0, days: days, today: today)) }
        .sorted { $0.day < $1.day }
    for (l, day) in ordered {
        let steps = l.served?.spec.steps ?? []
        var best: [String: (value: Double, words: String, loaded: Bool)] = [:]
        for s in l.results where s.step < steps.count {
            let v = steps[s.step].variant
            if let kg = s.kg, let reps = s.reps, let e = estimatedMax(kg: kg, reps: reps) {
                let words = "\(reps) × \(SessionWords.load(kg, pounds: pounds))"
                if best[v].map({ !$0.loaded || e > $0.value }) ?? true { best[v] = (e, words, true) }
            } else if let reps = s.reps, reps > 0, best[v]?.loaded != true {
                if best[v].map({ Double(reps) > $0.value }) ?? true { best[v] = (Double(reps), "\(reps) reps", false) }
            }
        }
        for (v, b) in best { byVariant[v, default: []].append((day, b.value, b.words, b.loaded)) }
    }
    return byVariant.map { v, points in
        let loaded = points.contains { $0.loaded }
        return LiftLine(
            variant: v, name: name(v), loaded: loaded,
            points: points.filter { !loaded || $0.loaded }.map { ($0.day, $0.value, $0.words) })
    }
    .filter { $0.points.count >= 2 }
    .sorted { $0.points.count != $1.points.count ? $0.points.count > $1.points.count : $0.name < $1.name }
}

struct ProgressScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @State private var all: [SessionLog]?
    @State private var weeksShown = 4
    @State private var km: Double?

    var body: some View {
        let logs = all ?? journal.sessionLogs
        let report = journal.record(logs, km: km)
        Page("Progress", back: { navigator.back() }) {
            header(logs)
            VStack(spacing: Space.xs) {
                totals(logs)
                trend(logs)
                weeks(report)
                BodyPhotosTile()
                lifts(logs)
                grades
                said
                medals(report)
            }
            .padding(.top, Space.l)
            history(logs).padding(.top, Space.xl)
        }
        .task {
            all = await journal.everySessionLog()
            km = await journal.workoutKm()
        }
    }

    @ViewBuilder private func header(_ logs: [SessionLog]) -> some View {
        let state = journal.coachState
        let week = journal.trainingProfile
            .flatMap { planHeadline(profile: $0, state: state, logs: logs, now: journal.clock(), days: journal.days) }
            .map { "Week \($0.week) of \($0.of)" }
        if let title = state.block?.goal ?? week {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(title).type(TypeScale.displayL).accessibilityAddTraits(.isHeader)
                if state.block != nil, let week { Text(week).type(TypeScale.bodyL, .muted) }
            }
        }
    }

    private func totals(_ logs: [SessionLog]) -> some View {
        let done = logs.filter { $0.outcome != .skipped }
        let minutes = done.reduce(0) { $0 + countedMinutes($1) }
        let lifted = done.reduce(0) { $0 + kgLifted($1.results) }
        return AdaptiveRow(spacing: Space.xs) {
            figure(journal.number(Double(done.count)), done.count == 1 ? "session" : "sessions")
            figure(journal.number((Double(minutes) / 6).rounded() / 10), "hours")
            if let km { figure(journal.number((km * 10).rounded() / 10), "km") }
            if lifted > 0 {
                let tonnes = lifted >= 10_000
                figure(tonnes ? journal.number((lifted / 100).rounded() / 10) : journal.number(lifted.rounded()), tonnes ? "tonnes lifted" : "kg lifted")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func figure(_ value: String, _ words: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            TileFigure(value)
            Text(words).type(TypeScale.bodyS, .muted)
        }
        .progressTile()
        .accessibilityElement(children: .combine)
    }

    /// The last eight weeks as marks, kept or not, with the run and what is owed.
    @ViewBuilder private func weeks(_ report: RecordReport) -> some View {
        if !report.statuses.isEmpty {
            let monday = journal.today.monday
            let began = report.statuses.compactMap { DayKey(parsing: $0.entry.ref.day)?.monday }.min() ?? monday
            let kept = Set(report.keptWeeks)
            let weeks = (0..<8).map { monday.adding(days: 7 * ($0 - 7)) }
            VStack(alignment: .leading, spacing: Space.s) {
                RecordSection("Weeks kept")
                DayMarks(
                    marks: weeks.map { $0 < began ? .none : kept.contains($0) ? .done : $0 == monday ? .now : .missed }, letters: [], training: true)
                AdaptiveRow(spacing: Space.xs) {
                    Text(report.streak == 1 ? "1 in a row" : "\(report.streak) in a row").type(TypeScale.label)
                    Spacer(minLength: 0)
                    if report.longestStreak > report.streak { Text("Longest \(report.longestStreak)").type(TypeScale.bodyS, .muted) }
                }
                ForEach(report.owed, id: \.ref) { e in
                    LinkRow("Make up \(e.snapshot?.spec.title ?? "a session")", value: DayKey(parsing: e.ref.day).map { journal.dayWords($0) }) {
                        navigator.start(.plannedSession(ref: e.ref.description))
                    }
                }
            }
            .progressTile()
            .accessibilityElement(children: .contain)
        }
    }

    /// Minutes in each of the last eight weeks, this one last.
    @ViewBuilder private func trend(_ logs: [SessionLog]) -> some View {
        let weeks = journal.minutesByWeek(8, in: logs)
        if weeks.contains(where: { $0 > 0 }) {
            VStack(alignment: .leading, spacing: Space.s) {
                RecordSection("Minutes a week")
                MinuteBars(values: weeks).frame(height: 96)
                AdaptiveRow(spacing: Space.xs) {
                    Text("\(journal.minutesWords(weeks[7])) this week").type(TypeScale.label)
                    Spacer(minLength: 0)
                    Text("\(journal.minutesWords(weeks[6])) last week").type(TypeScale.bodyS, .muted)
                }
            }
            .progressTile()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                "Minutes a week: \(journal.minutesWords(weeks[7])) this week, \(journal.minutesWords(weeks[6])) last week")
        }
    }

    @ViewBuilder private func lifts(_ logs: [SessionLog]) -> some View {
        let lines = Array(
            liftLines(
                logs, days: journal.days, today: journal.today, pounds: journal.trainingProfile?.liftsInPounds == true,
                name: journal.variantName(in: logs)
            ).prefix(4))
        if !lines.isEmpty {
            pairs(lines) { line in
                Button { navigator.open(.lift(line.variant)) } label: { LiftTile(line: line) }.buttonStyle(SkinPress(.linkRow))
            }
        }
        if logs.contains(where: { !$0.results.isEmpty }) { LinkRow("Your lifts") { navigator.open(.lifts) } }
    }

    /// The coach's grade for each of the last weeks, the newest last.
    @ViewBuilder private var grades: some View {
        let verdicts = journal.coachState.verdicts.sorted { $0.week < $1.week }.suffix(6)
        if !verdicts.isEmpty {
            VStack(alignment: .leading, spacing: Space.s) {
                Button { navigator.open(.medals) } label: { SectionHead("Weekly grades") }.buttonStyle(SkinPress(.linkRow))
                HStack(spacing: 0) {
                    ForEach(verdicts, id: \.week) { v in
                        VStack(spacing: 0) {
                            TileFigure(v.grade.rawValue)
                            Text(DayKey(parsing: v.week).map(journal.chartDay) ?? v.week).type(TypeScale.monoS, .muted)
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityElement(children: .combine)
                    }
                }
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            }
            .progressTile()
        }
    }

    /// What they said they would do, once its day is past or it is done, the newest first.
    @ViewBuilder private var said: some View {
        let settled = journal.commitmentsSaid.filter { $0.status != .open }.sorted { $0.by > $1.by }.prefix(6)
        if !settled.isEmpty {
            VStack(alignment: .leading, spacing: Space.s) {
                RecordSection("What you said you'd do")
                ForEach(settled) { c in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(c.what).type(TypeScale.label).multilineTextAlignment(.leading)
                        Text(c.stands).type(TypeScale.bodyS, .muted)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .progressTile()
        }
    }

    /// The latest medals and the nearest still to earn; opens the record.
    @ViewBuilder private func medals(_ report: RecordReport) -> some View {
        let held = journal.coachState.medals.sorted { $0.atMs > $1.atMs }.prefix(3), next = report.nextMedals.prefix(4 - held.count)
        Button { navigator.open(.medals) } label: {
            VStack(alignment: .leading, spacing: Space.s) {
                SectionHead("Medals", value: "\(journal.coachState.medals.count)")
                HStack(alignment: .top, spacing: Space.xs) {
                    ForEach(held, id: \.id) { m in medal(m.id, medalRule(m.id)?.title ?? m.id, earned: true) }
                    ForEach(next, id: \.id) { m in medal(m.id, medalRule(m.id)?.title ?? m.id, earned: false) }
                }
            }
            .progressTile()
        }
        .buttonStyle(SkinPress(.linkRow))
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens your record")
    }

    private func medal(_ id: String, _ title: String, earned: Bool) -> some View {
        VStack(spacing: Space.xxs) {
            MedalGlyph(face: MedalFace(id: id), earned: earned, size: 56)
            Text(title).type(TypeScale.bodyS, earned ? .text : .muted).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    /// Two across, a last odd one across the page.
    private func pairs<T: Identifiable, V: View>(_ all: [T], @ViewBuilder _ tile: @escaping (T) -> V) -> some View {
        VStack(spacing: Space.xs) {
            ForEach(Array(stride(from: 0, to: all.count, by: 2)), id: \.self) { i in
                TilePair { ForEach(all[i..<min(i + 2, all.count)]) { tile($0) } }
            }
        }
    }

    @ViewBuilder private func history(_ logs: [SessionLog]) -> some View {
        let since = journal.today.monday.adding(days: -7 * (weeksShown - 1))
        let dated = logs.map { (log: $0, day: doneDay($0, days: journal.days, today: journal.today)) }
            .sorted { ($0.day, $0.log.loggedAtMs ?? 0) > ($1.day, $1.log.loggedAtMs ?? 0) }
        let shown = dated.filter { !($0.day < since) }
        if !dated.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                GroupLabel("History")
                ForEach(shown, id: \.log.id) { item in
                    LinkRow(journal.sessionTitle(item.log), lead: journal.dayWords(item.day), value: outcomeWords(item.log)) {
                        navigator.open(.sessionLog(id: item.log.id))
                    }
                }
                if shown.count < dated.count {
                    QuietButton("Four more weeks") { weeksShown += 4 }.padding(.top, Space.s)
                }
            }
        }
    }

    private func outcomeWords(_ log: SessionLog) -> String {
        switch log.outcome {
        case .done: journal.minutesWords(countedMinutes(log))
        case .partial: "Part done"
        case .skipped: "Skipped"
        }
    }
}

private struct RecordSection: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title).type(TypeScale.bodyS, .muted).fontWeight(.semibold).accessibilityAddTraits(.isHeader)
    }
}

extension View {
    fileprivate func progressTile() -> some View {
        padding(Space.m).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).card(.tile)
    }
}

/// An exercise's best set each time as a line, its latest, and how far it has moved since the first.
private struct LiftTile: View {
    let line: LiftLine
    @Environment(JournalModel.self) private var journal

    var body: some View {
        let change = (line.points.last?.value ?? 0) - (line.points.first?.value ?? 0)
        VStack(alignment: .leading, spacing: Space.xs) {
            RecordSection(line.name)
            MiniLine(values: line.points.map(\.value))
            AdaptiveRow(spacing: Space.xxs) {
                Text(line.points.last?.words ?? "").type(TypeScale.bodyS, .muted)
                Spacer(minLength: 0)
                Text(changeWords(change)).type(TypeScale.label)
            }
        }
        .progressTile()
        .accessibilityElement(children: .combine)
    }

    private func changeWords(_ d: Double) -> String {
        let n = line.loaded ? (d * 10).rounded() / 10 : d.rounded()
        if n == 0 { return "Level" }
        let body = line.loaded ? journal.loadWords(n) : "\(Int(n)) reps"
        return n > 0 ? "+\(body)" : body
    }
}

/// One session: heart rate against target, each set (a tap corrects it), limits passed and how it felt.
struct SessionLogScreen: View {
    let logID: String
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @State private var deleting = false
    @State private var fixing: SetFix?
    @State private var fixes = false
    @State private var older: SessionLog?
    @Environment(ConversationModel.self) private var conversation
    @Environment(CoachCenter.self) private var coach

    var body: some View {
        let log = journal.sessionLogs.first { $0.id == logID } ?? older
        // Read here, not only in the card's closure: that alone would not draw the card again when a set is picked.
        let picked = fixing
        Page("Session", back: { navigator.back() }) {
            if let log {
                content(log)
            } else {
                Text("That session isn't there any more.").type(TypeScale.bodyL, .muted).padding(.top, Space.xl)
            }
        }
        .task(id: journal.sessionLogs.contains { $0.id == logID }) {
            if !journal.sessionLogs.contains(where: { $0.id == logID }) {
                older = await journal.everySessionLog().first { $0.id == logID }
            }
        }
        .popup(isPresented: $fixes) {
            if let fix = picked {
                SetFixPage(
                    name: fix.name, number: fix.set + 1, set: fix.current, loads: fix.loads, pounds: journal.sessionPerson.inPounds,
                    canStrike: !fix.adds, card: true, back: { fixes = false }
                ) { set in
                    fixes = false
                    Task {
                        await journal.run(
                            SessionFixSet.self,
                            .init(
                                logId: fix.logID, step: Int64(fix.step), set: Int64(fix.set), reps: set?.reps.map(Int64.init), kg: set?.kg,
                                seconds: set?.seconds.map(Int64.init), notDone: set == nil ? true : nil))
                    }
                }
            }
        }
        .asks(
            "Delete this session?", isPresented: $deleting,
            AskAnswer("Delete", danger: true) {
                Task {
                    let receipt = await journal.run(SessionDeleteLog.self, .init(logId: logID), confirmed: true)
                    if receipt?.outcome == .applied { navigator.back() }
                }
            })
    }

    @ViewBuilder private func content(_ log: SessionLog) -> some View {
        let steps = log.served?.spec.steps ?? []
        let name = journal.variantName(in: [log])
        VStack(alignment: .leading, spacing: Space.xs) {
            Text(journal.sessionTitle(log)).type(TypeScale.displayL).accessibilityAddTraits(.isHeader)
            Text(summary(log)).type(TypeScale.bodyL, .muted)
        }
        .padding(.top, Space.l)

        if let h = log.heart {
            AdaptiveRow(spacing: Space.xs) {
                heart("\(h.avgBpm)", "bpm average")
                heart("\(h.maxBpm)", "bpm highest")
                if h.targeted > 0 {
                    VStack(alignment: .leading, spacing: Space.xs) {
                        TileFigure("\(h.within)")
                        ShareBar(share: Double(h.within) / Double(h.targeted))
                        Text("of \(h.targeted) min in zone").type(TypeScale.bodyS, .muted)
                    }
                    .progressTile()
                    .accessibilityElement(children: .combine)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, Space.l)
        }

        SessionHeartGraph(log: log)

        let byStep = Dictionary(grouping: log.results, by: \.step)
        if !byStep.isEmpty {
            let lifted = kgLifted(log.results)
            VStack(alignment: .leading, spacing: Space.xs) {
                GroupLabel(lifted > 0 ? "\(journal.liftedWords(lifted)) lifted" : "Sets")
                ForEach(byStep.keys.sorted(), id: \.self) { step in
                    let title = step < steps.count ? steps[step].name ?? name(steps[step].variant) : "Step \(step + 1)"
                    VStack(alignment: .leading, spacing: Space.xxs) {
                        Text(title).type(TypeScale.rowTitle)
                        WordFlow(spacing: Space.xs) {
                            ForEach(Array((byStep[step] ?? []).enumerated()), id: \.offset) { i, s in
                                Button { fix(log, step, i, title, s) } label: {
                                    Chip(setWords(s)).frame(minHeight: Sizes.hitTarget)
                                }
                                .buttonStyle(SkinPress(.linkRow))
                                .accessibilityLabel("Set \(i + 1), \(setWords(s))")
                            }
                            addSet(log, step, title)
                        }
                    }
                    .progressTile()
                }
            }
            .padding(.top, Space.xxl)
        }

        let missing = steps.indices.filter { byStep[$0] == nil && steps[$0].seconds == nil && steps[$0].reps != nil }
        if !missing.isEmpty, log.outcome != .skipped {
            VStack(alignment: .leading, spacing: Space.xs) {
                GroupLabel("Not logged")
                ForEach(missing, id: \.self) { step in
                    let title = steps[step].name ?? name(steps[step].variant)
                    HStack {
                        Text(title).type(TypeScale.rowTitle)
                        Spacer()
                        addSet(log, step, title)
                    }
                    .progressTile()
                }
            }
            .padding(.top, Space.xl)
        }

        if !log.breaches.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                RecordSection("Limits passed")
                ForEach(Array(log.breaches.enumerated()), id: \.offset) { _, b in
                    ValueRow(
                        breachWords(b),
                        value: b.step < steps.count ? steps[b.step].name ?? name(steps[b.step].variant) : nil)
                }
            }
            .padding(.top, Space.xxl)
        }

        if log.outcome != .skipped, !log.isSnack {
            VStack(alignment: .leading, spacing: Space.l) {
                debrief(log)
                SessionAnswers(log: log) { navigator.start(.sessionFeedback(logID: log.id)) }
                if let f = log.feltNextDay { Text("\(f.rawValue.capitalizedFirst) the next day").type(TypeScale.body, .muted) }
            }
            .padding(.top, Space.xxl)
        }

        LinkRow("Delete this session", ink: .danger, chevron: false) { deleting = true }
            .padding(.top, Space.xxl)
    }

    private func heart(_ figure: String, _ words: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            TileFigure(figure)
            Text(words).type(TypeScale.bodyS, .muted)
        }
        .progressTile()
        .accessibilityElement(children: .combine)
    }

    private func summary(_ log: SessionLog) -> String {
        let when = journal.dayWords(doneDay(log, days: journal.days, today: journal.today))
        switch log.outcome {
        case .done: return "\(when), \(journal.minutesWords(countedMinutes(log)))"
        case .partial: return "\(when), part done, \(journal.minutesWords(countedMinutes(log)))"
        case .skipped: return "\(when), skipped"
        }
    }

    private func setWords(_ s: SetLog) -> String {
        if let seconds = s.seconds { return "\(seconds) s" }
        let reps = s.reps ?? 0
        guard let kg = s.kg, kg > 0 else { return "\(reps) reps" }
        return "\(reps) × \(journal.loadWords(kg))"
    }

    private func breachWords(_ b: BreachRecord) -> String {
        let value = b.value.formatted(.number.precision(.fractionLength(0...1)))
        switch b.kind {
        case .hrHigh, .hrLow, .hrStop: return "Heart rate \(value) bpm"
        case .kgHigh, .kgLow: return journal.loadWords(b.value)
        case .repsHigh, .repsLow: return "\(value) reps"
        }
    }

    private func fix(_ log: SessionLog, _ step: Int, _ set: Int, _ title: String, _ now: SetLog, adds: Bool = false) {
        let person = journal.sessionPerson
        let block = log.served.map(planFromSnapshot).flatMap { plan in PlayerSteps.of(plan).first { $0.stepIndex == step }?.block }
        let kind = block?.load, loaded = kind != nil || now.kg != nil || !(block?.needs.isDisjoint(with: [.dumbbells, .kettlebell, .gym]) ?? true)
        fixing = SetFix(
            logID: log.id, step: step, set: set, name: title, current: now, adds: adds,
            loads: loaded && now.seconds == nil ? setLoads(kind.flatMap { person.loads[$0] } ?? [], now.kg, pounds: person.inPounds) : nil)
        fixes = true
    }

    /// One more set of an exercise, starting from its last.
    @ViewBuilder private func addSet(_ log: SessionLog, _ step: Int, _ title: String) -> some View {
        let had = log.results.filter { $0.step == step }, spec = log.served?.spec.steps
        if log.results.count < SetLog.maxPerLog {
            Button {
                let asked = spec.flatMap { $0.indices.contains(step) ? $0[step] : nil }
                let hold = asked?.reps?.contains(" s") == true
                let new = had.last ?? SetLog(
                    step: step, reps: hold ? nil : SessionWords.range(asked?.reps)?.lowerBound ?? 10, kg: asked?.kg, seconds: hold ? 30 : nil)
                fix(log, step, had.count, title, new, adds: true)
            } label: { Chip("Add a set").frame(minHeight: Sizes.hitTarget) }
            .buttonStyle(SkinPress(.linkRow))
        }
    }

    /// The coach's words about it, or the way to ask for them.
    @ViewBuilder private func debrief(_ log: SessionLog) -> some View {
        let stage = SessionDebrief.shared.stage(log, conversation, coach, now: journal.clock())
        if stage != .none {
            VStack(alignment: .leading, spacing: Space.s) {
                GroupLabel("Your debrief")
                DebriefWords(log: log)
                if stage == .ask { PrimaryButton("Ask for your debrief") { Task { await SessionDebrief.shared.ask(log, conversation, coach) } } }
                if case .failed(let why) = stage, why != .enough {
                    QuietButton("Try again", ink: .text) { Task { await SessionDebrief.shared.ask(log, conversation, coach) } }
                }
            }
        }
    }
}

struct SetFix: Identifiable {
    let logID: String
    let step: Int
    let set: Int
    let name: String
    let current: SetLog
    /// A set that was never logged.
    var adds = false
    /// What it can be lifted with; nil for an exercise with no load.
    var loads: [Double]?
    var id: String { "\(logID)/\(step)/\(set)" }
}

/// Weeks kept, what is owed and the newest medal, in the conversation; opens Progress.
struct ProgressCard: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look
    @State private var all: [SessionLog]?

    var body: some View {
        let report = journal.record(all ?? journal.sessionLogs)
        let newest = journal.coachState.medals.max { $0.atMs < $1.atMs }
        Button {
            navigator.open(.trainingProgress)
        } label: {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(report.streak == 1 ? "1 week in a row" : "\(report.streak) weeks in a row").type(TypeScale.rowTitle)
                if !report.owed.isEmpty {
                    Text(report.owed.count == 1 ? "1 owed" : "\(report.owed.count) owed").type(TypeScale.body, .muted)
                }
                if let newest, let rule = medalRule(newest.id) {
                    Text(newest.detail ?? rule.title).type(TypeScale.body, .muted)
                }
            }
            .padding(Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
        .buttonStyle(SkinPress(.card))
        .accessibilityHint("Opens Progress")
        .task { all = await journal.everySessionLog() }
    }
}

/// A medal this phone stored, in the conversation: its name and, for a personal best, the lift. Opens Progress.
struct MedalCard: View {
    let id: String
    let detail: String?
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look

    var body: some View {
        let title = medalRule(id)?.title ?? "A medal"
        Button {
            navigator.open(.trainingProgress)
        } label: {
            CoachCard {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text("Medal").type(TypeScale.label, .muted)
                    Text(title).type(TypeScale.displayM)
                    if let detail { Text(detail).type(TypeScale.body, .muted) }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(SkinPress(.card))
        .transition(look.transition(.scale(scale: 0.96).combined(with: .opacity)))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(detail.map { "Medal: \(title), \($0)" } ?? "Medal: \(title)")
        .accessibilityHint("Opens Progress")
    }
}
