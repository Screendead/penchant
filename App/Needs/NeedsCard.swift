import Actions
import Engine
import Kit
import Store
import SwiftUI

/// The first thing the app needs, with its answers on the card: one tap answers it and the next slides in. "2 more"
/// opens the walk-through at the next. For Today and the coach's needs block; draws nothing when nothing is left.
struct NeedsCard: View {
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(\.accountFeed) private var account
    @Environment(\.look) private var look

    var body: some View {
        let needs = journal.answerable(journal.walkThrough, account)
        if let need = needs.first {
            ZStack(alignment: .topLeading) {
                NeedAnswers(need: need, more: needs.count > 1 ? more(needs) : nil)
                    .id(need.id)
                    .transition(
                        look.transition(.asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .leading))))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .clipped()
            .card(.needCard)
            .changes(on: need.id)
        }
    }

    private func more(_ needs: [Need]) -> FlowAction {
        FlowAction("\(needs.count - 1) more") {
            navigator.needWanted = needs[1].id
            navigator.start(.needs)
        }
    }
}

/// One Need's question and the shortest true answer to it. A kind whose answer needs a page opens that page.
struct NeedAnswers: View {
    let need: Need
    let more: FlowAction?
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(AppModel.self) private var app
    @Environment(SettingsModel.self) private var settings
    @Environment(SessionHost.self) private var host
    @Environment(\.accountFeed) private var account
    @Environment(\.notifier) private var notifier
    @Environment(\.dynamicTypeSize) private var size
    @State private var busy = false
    /// The urge chosen, filled while it saves.
    @State private var urge: Int?
    @State private var weight: Double?
    @State private var linkSent: Bool?

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            HStack(alignment: .top, spacing: Space.s) {
                VStack(alignment: .leading, spacing: Space.xxs) {
                    if let context { Text(context).type(TypeScale.bodyS, .muted).lineLimit(large ? nil : 2) }
                    // One line where a slightly smaller one holds it: every line here is height the dial loses.
                    ViewThatFits(in: .horizontal) {
                        Text(question).type(TypeScale.displayL).fixedSize()
                        Text(question).type(TypeScale.displayL.scaled(0.85)).fixedSize()
                        Text(question).type(TypeScale.displayL).minimumScaleFactor(0.7).lineLimit(large ? nil : 2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityAddTraits(.isHeader)
                }
                Spacer(minLength: 0)
                if let more, !large {
                    // Its target is taller than its words; the words sit on the first line.
                    QuietButton(more.title, action: more.action).padding(.vertical, -Space.s)
                }
            }
            answers.disabled(busy)
            if let more, large { QuietButton(more.title, action: more.action) }
        }
        .padding(.horizontal, Space.m)
        .padding(.vertical, Space.s)
    }

    private var large: Bool { size.isAccessibilitySize }

    // MARK: The question

    private var question: String {
        switch need.kind {
        case .stillThere: "Still there?"
        case .yesterdaysGaps:
            switch gaps.count {
            case 1: "\(gaps[0].name) yesterday?"
            case 2: "\(gaps[0].name) or \(gaps[1].name) yesterday?"
            default: "Anything yesterday?"
            }
        case .todaysSession: session?.plan.title ?? need.title
        case .sessionFeedback: "How was it?"
        case .nextMorningCheck: "How do you feel today?"
        case .tonight: journal.tonight?.meal.name ?? need.title
        case .saveRecoveryKey: "Save your recovery key"
        case .logFirstOne: "Log your first one"
        default: need.title
        }
    }

    /// The small line over the question: when, or what it is about.
    private var context: String? {
        switch need.kind {
        case .checkIn: "Asked at \(journal.timeWords(need.appears))"
        case .stillThere: need.id.subject.flatMap(journal.urge).map { UrgeWords.which($0, in: journal) }
        case .todaysSession: session.map { "\(journal.timeWords($0.at)), \($0.plan.minutes) min" }
        case .sessionFeedback, .nextMorningCheck:
            journal.sessionLogs.first { $0.id == need.id.subject }?.served?.spec.title
        case .tonight: "Tonight"
        case .weighIn: last.map { "Last: \(journal.weightWords(kg: $0.kg, units: settings.units))" }
        case .refusedChanges: refused.count == 1 ? refused[0].words : nil
        case .verifyEmail: linkSent.map { $0 ? "Sent. Open the link in the email." : "That didn't send. Try again." }
        default: nil
        }
    }

    // MARK: The answers

    @ViewBuilder private var answers: some View {
        switch need.kind {
        case .checkIn:
            UrgeScale(chosen: urge, ends: false) { n in checkIn(n) }
        case .stillThere:
            row {
                NeedAnswerButton("Gone") { resolve(.passed) }
                NeedAnswerButton("Still there") { resolve(.stillThere) }
                NeedAnswerButton("Had one") { resolve(.hadOne) }
            }
        case .yesterdaysGaps:
            row {
                NeedAnswerButton("Nothing") {
                    run { await journal.run(DayMarkClean.self, .init(day: yesterday.text, habitIds: need.subjects)) }
                }
                NeedAnswerButton("Add", filled: true) {
                    if gaps.count == 1 { navigator.start(.logHabit(id: gaps[0].id, day: yesterday)) } else { openPage() }
                }
            }
        case .todaysSession:
            row {
                NeedAnswerButton("Not today") { putAway(days: 1) }
                NeedAnswerButton("Start", filled: true) { start() }
            }
        case .sessionFeedback:
            row {
                ForEach([(Felt.good, "Good"), (.fine, "Fine"), (.drained, "Drained"), (.worse, "Worse")], id: \.1) { felt, words in
                    NeedAnswerButton(words) {
                        run { await journal.run(SessionFeedbackSave.self, .init(logID: need.id.subject ?? "", felt: felt)) }
                    }
                }
            }
        case .nextMorningCheck:
            row {
                ForEach([(Felt.good, "Good"), (.fine, "Fine"), (.drained, "Sore"), (.worse, "Hurting")], id: \.1) { felt, words in
                    NeedAnswerButton(words) {
                        run { await journal.run(SessionMorningCheck.self, .init(logID: need.id.subject ?? "", felt: felt)) }
                    }
                }
            }
        case .tonight:
            row {
                NeedAnswerButton("Something else") { navigator.start(.meal(day: journal.today)) }
                NeedAnswerButton("I had this", filled: true) { had() }
            }
        case .weighIn:
            if let last {
                AmountStepper(
                    value: Binding(get: { weight ?? inUnits(last.kg) }, set: { weight = ($0 * 10).rounded() / 10 }),
                    unit: unitWord, in: (20 * perKg).rounded(.up)...(400 * perKg).rounded(.down), step: 0.1,
                    text: { journal.number($0) })
                row {
                    NeedAnswerButton("Skip") { putAway(days: 1) }
                    NeedAnswerButton("Save", filled: true) {
                        run { await journal.run(WeightLog.self, .init(value: weight ?? inUnits(last.kg), unit: settings.units)) }
                    }
                }
            } else {
                row {
                    NeedAnswerButton("Skip") { putAway(days: 1) }
                    NeedAnswerButton("Add your weight", filled: true) { navigator.start(.weight) }
                }
            }
        case .refusedChanges:
            row {
                if refused.count > 1 { NeedAnswerButton("See them") { openPage() } }
                NeedAnswerButton("Dismiss") {
                    busy = true
                    Task {
                        for change in refused { await account?.dismiss(change) }
                        busy = false
                    }
                }
            }
        case .logFirstOne:
            row {
                ForEach(need.subjects.compactMap(journal.habit).prefix(3), id: \.id) { habit in
                    NeedAnswerButton(habit.name) { run { await journal.logOne(habit) } }
                }
            }
        case .verifyEmail:
            row {
                NeedAnswerButton("Later") { putAway(days: 1) }
                NeedAnswerButton("Send the link again", filled: true) {
                    busy = true
                    Task {
                        linkSent = await app.sendVerificationEmail()
                        busy = false
                    }
                }
            }
        case .saveRecoveryKey:
            row {
                NeedAnswerButton("Later") { putAway(days: 7) }
                NeedAnswerButton("Save it", filled: true) { navigator.start(.recoveryKey) }
            }
        case .saveBackup:
            row {
                NeedAnswerButton("Not this month") { putAway(days: 30) }
                NeedAnswerButton("Save one", filled: true) { navigator.start(.backup) }
            }
        case .ladderConfirm:
            row {
                NeedAnswerButton("Later") { putAway(days: 1) }
                NeedAnswerButton("Open", filled: true) { openPage() }
            }
        case .guessThisWeek:
            row {
                NeedAnswerButton("Guess", filled: true) { navigator.start(.week(journal.today.monday.adding(days: -7), at: .guess)) }
            }
        }
    }

    private func row<V: View>(@ViewBuilder _ content: () -> V) -> some View {
        AdaptiveRow(spacing: Space.xs, content: content)
    }

    // MARK: What it is about

    private var gaps: [Habit] { need.subjects.compactMap(journal.habit) }
    /// The engine's yesterday: the late day before now's, so 00:30 still belongs to the evening before.
    private var yesterday: DayKey { journal.days.lateDay(of: journal.clock()).adding(days: -1) }
    private var session: ScheduledSession? {
        journal.scheduled(count: 1).first { ($0.ref ?? $0.plan.key) == need.id.subject }
    }
    private var refused: [RefusedChange] { account?.refused ?? [] }
    private var last: WeighIn? { journal.weighIns.map(\.weighIn).max { $0.atMs < $1.atMs } }
    private var perKg: Double { settings.units == .pounds ? 1 / 0.45359237 : 1 }
    private var unitWord: String { settings.units == .pounds ? "lb" : "kg" }
    private func inUnits(_ kg: Double) -> Double { (kg * perKg * 10).rounded() / 10 }

    // MARK: Writes

    private func run(_ work: @escaping @MainActor () async -> ActionReceipt?) {
        busy = true
        Task {
            _ = await work()
            busy = false
        }
    }

    private func putAway(days: Int) {
        journal.putAway(need, until: journal.days.start(of: journal.today.adding(days: days)))
    }

    private func openPage() {
        navigator.needWanted = need.id
        navigator.start(.needs)
    }

    private func checkIn(_ n: Int) {
        guard let promptID = need.id.subject else { return }
        urge = n
        busy = true
        Task {
            if await CheckInFlow.save(n, promptID: promptID, at: need.appears, journal: journal, notifier: notifier) {
                if CheckInFlow.asksMood(promptID, journal) { navigator.start(.checkInMood(promptID: promptID)) }
            } else {
                urge = nil
            }
            busy = false
        }
    }

    private func resolve(_ outcome: UrgeOutcome) {
        guard let urge = need.id.subject.flatMap(journal.urge) else { return }
        busy = true
        Task {
            if await UrgeWords.resolve(urge.id, outcome, journal: journal, notifier: notifier) {
                navigator.askAmount(after: outcome, of: urge, journal)
            }
            busy = false
        }
    }

    private func start() {
        guard let s = session else { return }
        try? host.start(s.plan, ref: SessionRef.parse(s.ref.map(JSONValue.string)), from: .phone)
        navigator.start(.player)
    }

    private func had() {
        guard let tonight = journal.tonight else { return }
        busy = true
        Task {
            await journal.runPlan(MealPlanHad.self, .init(planID: tonight.planID, mealID: tonight.ref.id))
            busy = false
        }
    }
}

/// One answer on a Need's card, sharing the row with the others.
struct NeedAnswerButton: View {
    let title: String
    let filled: Bool
    let action: () -> Void
    @Environment(\.look) private var look

    init(_ title: String, filled: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.filled = filled
        self.action = action
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: look.corner(Radius.pill))
        Button(action: action) {
            Text(title)
                .type(TypeScale.label, filled ? .onAccent : .text)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, Space.xs)
                .frame(maxWidth: .infinity, minHeight: Sizes.hitTarget)
                .background(filled ? look.palette.accent.color : .clear, in: shape)
                .overlay { if !filled { shape.strokeBorder(look.palette.outline.color, lineWidth: 1.5) } }
                .contentShape(shape)
        }
        .buttonStyle(SkinPress(filled ? .primaryButton : .chip))
    }
}
