import Actions
import Engine
import Kit
import Store
import SwiftUI

/// An urge: which habit (when `habitID` is nil), then how strong, which saves it. With "Ask “Still there?” in 15 minutes"
/// on, which stays as it was left, that is all; else whether it passed, with this week's urge counts, which is optional.
struct UrgeFlow: View {
    enum Step: Hashable { case habit, strength, outcome }

    let habitID: String?

    @State private var step: Step
    @State private var chosen: String?
    @State private var urgeID: String?
    @State private var saving = false
    /// Whether the saved urge has arrived from the store; it can lag the write by a moment.
    @State private var seen = false
    @State private var refused = false
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(SettingsModel.self) private var settings
    @Environment(\.notifier) private var notifier

    /// `urgeID` opens on the outcome page of an urge already saved, for renders.
    init(habitID: String?, urgeID: String? = nil) {
        self.habitID = habitID
        _chosen = State(initialValue: habitID)
        _urgeID = State(initialValue: urgeID)
        _step = State(initialValue: urgeID != nil ? .outcome : habitID == nil ? .habit : .strength)
    }

    private var pages: Int { habitID == nil ? 3 : 2 }
    private var offset: Int { habitID == nil ? 1 : 0 }
    private var urge: Urge? { urgeID.flatMap { journal.urge($0) } }
    private var close: FlowAction { FlowAction("Close") { navigator.endFlow() } }

    var body: some View {
        FlowSteps(step) { step in
            switch step {
            case .habit: habitPage
            case .strength: strengthPage
            case .outcome: outcomePage
            }
        }
        .onChange(of: urge != nil, initial: true) { _, here in
            if here { return seen = true }
            // Undo on the bar took the urge back: ask its strength again.
            guard seen, step == .outcome else { return }
            seen = false
            urgeID = nil
            step = .strength
        }
    }

    // MARK: Pages

    @ViewBuilder private var habitPage: some View {
        let habits = journal.activeHabits
        if habits.isEmpty {
            FlowPage("Add a habit first, then log an urge for it.", leave: close)
        } else {
            FlowPage("Which habit?", page: 0, of: pages, leave: close) {
                VStack(spacing: ChoiceRow.gap) {
                    ForEach(habits, id: \.id) { habit in
                        ChoiceRow(habit.name, habitSlot: journal.slot(of: habit.id)) {
                            chosen = habit.id
                            step = .strength
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private var strengthPage: some View {
        if let id = chosen, let habit = journal.habit(id) {
            FlowPage(
                "How strong is it?", page: offset, of: pages, back: habitID == nil ? { step = .habit } : nil,
                leave: close
            ) {
                VStack(alignment: .leading, spacing: Space.l) {
                    HStack(spacing: Space.s) {
                        HabitDot(slot: journal.slot(of: id))
                        Text(habit.name).type(TypeScale.body, .muted)
                    }
                    .accessibilityElement(children: .combine)
                    UrgeScale(from: Int(Limits.minUrge), chosen: nil) { n in Task { await log(Int64(n), for: id) } }.disabled(saving)
                    SwitchRow(
                        "Ask \u{201C}Still there?\u{201D} in 15 minutes", value: refused ? "Notifications are off for Penchant" : nil,
                        on: Binding(get: { settings.isOn(.stillThereReminders) }, set: { on in Task { await askLater(on) } }))
                        .padding(.top, Space.l)
                }
            }
        } else {
            FlowPage("That habit isn't there any more.", leave: close)
        }
    }

    @ViewBuilder private var outcomePage: some View {
        if let id = urgeID, let habit = urge?.viceID ?? chosen, urge != nil || !seen {
            FlowPage(
                "Did it pass?", page: offset + 1, of: pages, leave: FlowAction("Done") { navigator.endFlow() }
            ) {
                VStack(alignment: .leading, spacing: Space.xxl) {
                    OutcomeRows(enabled: !saving) { outcome in Task { await resolve(id, outcome) } }
                    Text(UrgeWords.week(of: habit, in: journal))
                        .type(TypeScale.body, .muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        } else {
            FlowPage("That urge isn't there any more.", leave: close)
        }
    }

    // MARK: Writes

    private func log(_ level: Int64, for habitID: String) async {
        saving = true
        defer { saving = false }
        guard let receipt = await journal.run(UrgeLog.self, .init(habitId: habitID, level: level)),
            receipt.outcome == .applied,
            let id = receipt.refs.first(where: { $0.collection == .urges })?.id
        else { return }
        guard settings.isOn(.stillThereReminders) else {
            urgeID = id
            return step = .outcome
        }
        await UrgeWords.askLater(id, journal: journal, notifier: notifier)
        navigator.endFlow()
    }

    private func resolve(_ id: String, _ outcome: UrgeOutcome) async {
        saving = true
        defer { saving = false }
        guard let urge = journal.urge(id), await UrgeWords.resolve(id, outcome, journal: journal, notifier: notifier) else { return }
        navigator.endFlow()
        navigator.askAmount(after: outcome, of: urge, journal)
    }

    /// Turned on, notifications are asked for first; refused, it stays off and says why.
    private func askLater(_ on: Bool) async {
        refused = false
        if on, await notifier.permission() != .allowed, !(await notifier.ask()) { return refused = true }
        settings.set(.stillThereReminders, .on(on))
    }
}

/// "Still there?" for one urge: passed, still there, or had one (`UrgeResolve`). `done` is set inside the Needs
/// walk-through, which draws its own way out; alone, the flow closes itself.
struct StillThereFlow: View {
    let urgeID: String
    var done: (() -> Void)?

    @State private var saving = false
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.notifier) private var notifier
    @Environment(\.walkThroughStep) private var step

    private var urge: Urge? { journal.urge(urgeID) }
    private var finish: () -> Void { done ?? { navigator.endFlow() } }
    private var leave: FlowAction { WalkThroughStep.leave(step, done: finish) }

    var body: some View {
        if let urge, !urge.locked {
            if let outcome = urge.content.outcome {
                page(UrgeWords.answered(outcome), primary: FlowAction("Done", action: finish))
            } else {
                page("Still there?", eyebrow: UrgeWords.which(urge, in: journal)) {
                    OutcomeRows(gone: "Gone", enabled: !saving) { outcome in Task { await resolve(urge, outcome) } }
                }
            }
        } else {
            page("That urge isn't there any more.", primary: FlowAction("Done", action: finish))
        }
    }

    private func page(
        _ title: String, eyebrow: String? = nil, primary: FlowAction? = nil,
        @ViewBuilder content: () -> some View = { EmptyView() }
    ) -> some View {
        FlowPage(
            title, eyebrow: eyebrow, page: step?.page ?? 0, of: step?.pages ?? 1, back: step?.back, leave: leave,
            primary: primary, content: content)
    }

    private func resolve(_ urge: Urge, _ outcome: UrgeOutcome) async {
        saving = true
        defer { saving = false }
        guard await UrgeWords.resolve(urge.id, outcome, journal: journal, notifier: notifier) else { return }
        finish()
        navigator.askAmount(after: outcome, of: urge, journal)
    }
}

// MARK: Pieces

private struct OutcomeRows: View {
    var gone = "Passed"
    let enabled: Bool
    let pick: (UrgeOutcome) -> Void

    var body: some View {
        VStack(spacing: ChoiceRow.gap) {
            ChoiceRow(gone) { pick(.passed) }
            ChoiceRow("Still there") { pick(.stillThere) }
            ChoiceRow("Had one") { pick(.hadOne) }
        }
        .disabled(!enabled)
    }
}

/// The words and writes the two flows share.
@MainActor enum UrgeWords {
    /// "Vape: 3 urges this week, 2 passed." Monday to today.
    static func week(of habitID: String, in journal: JournalModel) -> String {
        let monday = journal.today.monday
        let week = journal.urges.filter {
            $0.viceID == habitID && journal.days.day(containing: $0.createdAt.date) >= monday
        }
        let passed = week.filter { $0.content.outcome == .passed }.count
        let name = journal.habit(habitID)?.name ?? "This habit"
        let urges = "\(week.count) \(week.count == 1 ? "urge" : "urges") this week"
        return passed == 0 ? "\(name): \(urges)." : "\(name): \(urges), \(passed) passed."
    }

    /// "Vape at 14:20, 4 of 5": the page's context line, so no full stop.
    static func which(_ urge: Urge, in journal: JournalModel) -> String {
        let name = journal.habit(urge.viceID)?.name ?? "An urge"
        let time = journal.timeWords(urge.createdAt.date)
        let day = journal.days.day(containing: urge.createdAt.date)
        let when = day == journal.today ? time : "\(time) \u{00B7} \(journal.dayWords(day))"
        guard let level = urge.content.strength else { return "\(name) at \(when)" }
        return "\(name) at \(when), \(level) of \(Limits.maxUrge)"
    }

    static func outcome(_ outcome: UrgeOutcome) -> String {
        switch outcome {
        case .passed: "Passed"
        case .stillThere: "Still there"
        case .hadOne: "Had one"
        }
    }

    static func answered(_ outcome: UrgeOutcome) -> String {
        switch outcome {
        case .passed: "It passed."
        case .stillThere: "Saved as still there."
        case .hadOne: "Saved as had one."
        }
    }

    /// Names neither the habit nor the strength: it shows on the Lock Screen.
    static func notification(for urgeID: String, at: Date?, in journal: JournalModel) -> PlannedNotification {
        let now = journal.clock()
        return PlannedNotification(
            id: urgeID, kind: .stillThere, fireAt: now.addingTimeInterval(15 * 60),
            title: "Still there?", body: "The urge from \(journal.timeWords(at ?? now)).")
    }

    /// "Still there?" in 15 minutes: a notification while the day has room, and the question in the app either way.
    static func askLater(_ id: String, journal: JournalModel, notifier: any Notifying) async {
        journal.urgeFollowUps.insert(id)
        guard await notifier.permission() == .allowed else { return }
        await notifier.scheduleWithinBudget(notification(for: id, at: journal.urge(id)?.createdAt.date, in: journal), days: journal.days)
    }

    /// Saves the outcome and drops the urge's pending "Still there?". False when nothing was saved.
    static func resolve(_ urgeID: String, _ outcome: UrgeOutcome, journal: JournalModel, notifier: any Notifying)
        async -> Bool
    {
        guard let receipt = await journal.run(UrgeResolve.self, .init(urgeId: urgeID, outcome: outcome)),
            receipt.outcome == .applied
        else { return false }
        journal.urgeFollowUps.remove(urgeID)
        await notifier.cancel(ids: [urgeID])
        return true
    }
}

extension Navigator {
    /// "Had one": how much and when, on that habit's own pages.
    func askAmount(after outcome: UrgeOutcome, of urge: Urge, _ journal: JournalModel) {
        if outcome == .hadOne { start(.logHabit(id: urge.viceID, day: journal.today)) }
    }
}

/// An urge noted earlier: its strength, what happened, and Delete.
struct UrgeEditFlow: View {
    let urgeID: String
    @State private var level: Int?
    @State private var outcome: UrgeOutcome?
    @State private var opened: Urge?
    @State private var looked = false
    @State private var saving = false
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.notifier) private var notifier

    private var close: FlowAction { FlowAction("Close") { navigator.endFlow() } }
    private var delete: FlowAction { FlowAction("Delete", enabled: !saving, ink: .danger) { Task { await remove() } } }

    var body: some View {
        Group {
            if let urge = opened, urge.locked {
                FlowPage("This urge will not open on this device.", leave: close, secondary: delete)
            } else if let urge = opened {
                let changed = level.map(Int64.init) != urge.content.strength || outcome != urge.content.outcome
                FlowPage(
                    "How strong was it?", eyebrow: UrgeWords.which(urge, in: journal), leave: close,
                    primary: FlowAction("Save", enabled: changed && !saving) { Task { await save(urge) } }, secondary: delete
                ) {
                    VStack(alignment: .leading, spacing: Space.xxl) {
                        UrgeScale(from: Int(Limits.minUrge), chosen: level) { level = $0 }
                        VStack(alignment: .leading, spacing: Space.s) {
                            Text("What happened?").type(TypeScale.rowTitle)
                            VStack(spacing: ChoiceRow.gap) {
                                ForEach([UrgeOutcome.passed, .stillThere, .hadOne], id: \.self) { o in
                                    ChoiceRow(UrgeWords.outcome(o), selected: outcome == o) { outcome = o }
                                }
                            }
                        }
                    }
                }
            } else {
                FlowPage(looked ? "That urge isn't there any more." : "", leave: close)
            }
        }
        .task {
            if let live = journal.urge(urgeID) { opened = live } else { opened = await journal.record(.urges, byID: urgeID)?.urge }
            level = opened?.content.strength.map(Int.init)
            outcome = opened?.content.outcome
            looked = true
        }
    }

    private func save(_ urge: Urge) async {
        saving = true
        defer { saving = false }
        let answered = outcome != urge.content.outcome ? outcome : nil
        guard
            await journal.run(UrgeEdit.self, .init(urgeId: urgeID, level: level.map(Int64.init), outcome: answered))?.outcome == .applied
        else { return }
        if answered != nil { await letGo() }
        navigator.endFlow()
        if let answered { navigator.askAmount(after: answered, of: urge, journal) }
    }

    private func remove() async {
        saving = true
        defer { saving = false }
        guard await journal.run(UrgeDelete.self, .init(urgeId: urgeID), confirmed: true)?.outcome == .applied else { return }
        await letGo()
        navigator.endFlow()
    }

    /// Its "Still there?" has nothing left to ask.
    private func letGo() async {
        journal.urgeFollowUps.remove(urgeID)
        await notifier.cancel(ids: [urgeID])
    }
}
