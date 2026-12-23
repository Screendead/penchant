import Actions
import Engine
import Kit
import Store
import SwiftUI

/// An urge: which habit (when `habitID` is nil), how strong, then whether it passed, with this week's urge counts
/// in plain words and "Ask me in 15 minutes". The urge is saved on the strength page; the outcome is optional.
struct UrgeFlow: View {
    enum Step: Hashable { case habit, strength, outcome }

    let habitID: String?

    @State private var step: Step
    @State private var chosen: String?
    @State private var urgeID: String?
    @State private var saving = false
    /// Whether the saved urge has arrived from the store; it can lag the write by a moment.
    @State private var seen = false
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
                    StrengthRows(enabled: !saving) { level in Task { await log(level, for: id) } }
                }
            }
        } else {
            FlowPage("That habit isn't there any more.", leave: close)
        }
    }

    @ViewBuilder private var outcomePage: some View {
        if let id = urgeID, let habit = urge?.viceID ?? chosen, urge != nil || !seen {
            FlowPage(
                "Did it pass?", page: offset + 1, of: pages, leave: FlowAction("Done") { navigator.endFlow() },
                secondary: settings.isOn(.stillThereReminders)
                    ? FlowAction("Ask me in 15 minutes", enabled: !saving) { Task { await askLater(id) } } : nil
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
        urgeID = id
        step = .outcome
    }

    private func resolve(_ id: String, _ outcome: UrgeOutcome) async {
        saving = true
        defer { saving = false }
        guard let urge = journal.urge(id), await UrgeWords.settle(urge, outcome, journal: journal, notifier: notifier) else { return }
        navigator.endFlow()
    }

    private func askLater(_ id: String) async {
        saving = true
        defer { saving = false }
        journal.urgeFollowUps.insert(id)
        var allowed = false
        switch await notifier.permission() {
        case .allowed: allowed = true
        case .notAsked: allowed = await notifier.ask()
        case .denied: break
        }
        // Refused notifications or a full day still leave the follow-up: the Needs ask it in the app.
        if allowed {
            await notifier.scheduleWithinBudget(
                UrgeWords.notification(for: id, at: urge?.createdAt.date, in: journal), days: journal.days)
        }
        navigator.endFlow()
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
        if await UrgeWords.settle(urge, outcome, journal: journal, notifier: notifier) { finish() }
    }
}

// MARK: Pieces

/// The five strengths, faint first; a tap answers.
private struct StrengthRows: View {
    let enabled: Bool
    let pick: (Int64) -> Void

    var body: some View {
        VStack(spacing: ChoiceRow.gap) {
            ForEach(Array(UrgeLog.strengthWords.enumerated()), id: \.offset) { i, words in
                let level = Limits.minUrge + Int64(i)
                ChoiceRow(words) { pick(level) }
                    .accessibilityValue("\(level) of \(Limits.maxUrge)")
            }
        }
        .disabled(!enabled)
    }
}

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

    /// "Vape at 14:20, very strong": the page's context line, so no full stop.
    static func which(_ urge: Urge, in journal: JournalModel) -> String {
        let name = journal.habit(urge.viceID)?.name ?? "An urge"
        let time = journal.timeWords(urge.createdAt.date)
        let day = journal.days.day(containing: urge.createdAt.date)
        let when = day == journal.today ? time : "\(time) \u{00B7} \(journal.dayWords(day))"
        guard let word = urge.content.strength.flatMap(UrgeLog.strengthWord) else { return "\(name) at \(when)" }
        return "\(name) at \(when), \(word)"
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

    /// Saves the outcome; "Had one" logs one of the habit now, which the Undo bar takes back. False when nothing was
    /// saved.
    @discardableResult
    static func settle(_ urge: Urge, _ outcome: UrgeOutcome, journal: JournalModel, notifier: any Notifying) async -> Bool {
        guard await resolve(urge.id, outcome, journal: journal, notifier: notifier) else { return false }
        if outcome == .hadOne, let habit = journal.habit(urge.viceID) { await journal.logOne(habit, on: journal.today) }
        return true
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
