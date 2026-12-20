import Actions
import Engine
import Kit
import Store
import SwiftUI

/// The amount, the time, then "What was going on?" for one habit.
struct LogHabitFlow: View {
    let habitID: String
    let day: DayKey
    let start: EntryPages.Step
    let read: LabelFields?

    /// `start` opens on a later page and `read` with a label already read, for renders.
    init(habitID: String, day: DayKey, start: EntryPages.Step = .amount, read: LabelFields? = nil) {
        self.habitID = habitID
        self.day = day
        self.start = start
        self.read = read
    }

    var body: some View { EntryPages(habitID: habitID, day: day, editing: nil, start: start, read: read) }
}

/// The pages of one entry, new or existing. A new entry is written only by the amount page's primary; after that
/// the same pages edit it, so Back from "What was going on?" never logs it twice.
struct EntryPages: View {
    enum Step: Hashable { case amount, time, context, label }

    let habitID: String
    let day: DayKey
    /// The entry the flow opened on; nil while logging a new one.
    let editing: Entry?

    @State private var step: Step
    @State private var amount: Double
    /// Nil: the day's default stamp (now, today).
    @State private var at: Date?
    @State private var minutes: Double = 0
    @State private var entryID: String?
    @State private var savedAmount: Double
    @State private var savedAt: Date?
    /// The entry's own strength, from a label read here; it wins over the habit's.
    @State private var abv: Double?
    @State private var caffeineMg: Double?
    @State private var savedAbv: Double?
    @State private var savedCaffeineMg: Double?
    /// The drink's name from the label, for the line under the time.
    @State private var readName: String?
    @State private var saving = false
    @State private var confirming = false
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(AppModel.self) private var app
    @Environment(\.look) private var look

    init(
        habitID: String, day: DayKey, editing: Entry?, amount: Double = 1, start: Step = .amount,
        read: LabelFields? = nil
    ) {
        self.habitID = habitID
        self.day = day
        self.editing = editing
        let at = editing?.createdAt.date
        _step = State(initialValue: start)
        _amount = State(initialValue: amount)
        _at = State(initialValue: at)
        _entryID = State(initialValue: editing?.id)
        _savedAmount = State(initialValue: amount)
        _savedAt = State(initialValue: at)
        _abv = State(initialValue: read?.abv ?? editing?.content.abv)
        _caffeineMg = State(initialValue: read?.caffeineMg ?? editing?.content.caffeineMg)
        _readName = State(initialValue: read?.name)
        _savedAbv = State(initialValue: editing?.content.abv)
        _savedCaffeineMg = State(initialValue: editing?.content.caffeineMg)
    }

    private var habit: Habit? { journal.habit(habitID) }
    private var changed: Bool {
        amount != savedAmount || at != savedAt || abv != savedAbv || caffeineMg != savedCaffeineMg
    }
    private var shownTime: Date { at ?? journal.defaultTime(on: day) ?? journal.clock() }
    private var exists: Bool? { entryID.map { journal.entry($0) != nil } }

    var body: some View {
        ZStack {
            if let habit {
                switch step {
                case .amount: amountPage(habit).transition(look.transition(.move(edge: .leading)))
                case .time: timePage.transition(look.transition(.move(edge: .trailing)))
                case .context:
                    if let entryID {
                        WhatWasGoingOn(
                            entryID: entryID, opened: editing, page: 1, of: 2, back: { step = .amount }, done: { finish(entryID) }
                        )
                        .transition(look.transition(.move(edge: .trailing)))
                    }
                case .label:
                    LabelFlow(
                        target: .amount(habitID: habitID, day: day), back: { step = .amount },
                        done: { read in useStrength(read) }
                    )
                    .transition(look.transition(.move(edge: .trailing)))
                }
            } else {
                FlowPage("That habit isn't there any more.", leave: FlowAction("Close") { navigator.endFlow() })
            }
        }
        .changes(on: step)
        .onAppear {
            guard step == .time else { return }
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) { openTime() }
        }
        .onChange(of: exists) { was, now in
            // Undo on the bar took the entry back: start again from the amount, or leave an edit.
            guard was == true, now == false else { return }
            if editing != nil { return navigator.endFlow() }
            entryID = nil
            savedAmount = amount
            savedAt = nil
            at = nil
            step = .amount
        }
        .confirmationDialog(
            confirmTitle, isPresented: $confirming, titleVisibility: .visible
        ) {
            Button("Log \(habit.map { journal.amountWords(amount, of: $0) } ?? "")") {
                Task { await log(confirmed: true) }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    // MARK: Pages

    private func amountPage(_ habit: Habit) -> some View {
        let words = journal.amountWords(amount, of: habit)
        let primary: FlowAction =
            if entryID == nil {
                FlowAction("Log \(words)", enabled: !saving) { Task { await log(confirmed: false) } }
            } else if changed {
                FlowAction("Save \(words)", enabled: !saving) { Task { await save() } }
            } else {
                FlowAction("Next") { step = .context }
            }
        let secondary =
            editing == nil
            ? FlowAction("Change the time") { openTime() }
            : FlowAction("Delete", enabled: !saving, ink: .danger) { Task { await delete() } }
        return FlowPage(
            "How much \(habit.name.lowercased())?", page: 0, of: 2,
            leave: FlowAction("Close") { close() }, primary: primary, secondary: secondary
        ) {
            VStack(spacing: Space.xxxl) {
                AmountStepper(
                    value: $amount, unit: unitWord(amount, of: habit), in: min(1, amount)...max(99, amount),
                    text: { journal.number($0) })
                Button { openTime() } label: {
                    Text(timeLine).type(TypeScale.body, .muted).multilineTextAlignment(.center)
                        .frame(minHeight: Sizes.hitTarget)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Change the time")
                Button { step = .label } label: {
                    Text(strengthLine ?? "Read a label").type(TypeScale.body, .muted).underline()
                        .frame(minHeight: Sizes.hitTarget)
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var timePage: some View {
        FlowPage(
            "What time?", page: 0, of: 2, back: { step = .amount },
            leave: FlowAction("Close") { navigator.endFlow() },
            primary: FlowAction("Done") { pickTime() }
        ) {
            AmountStepper(
                value: $minutes, unit: dayName, in: 0...latestMinute, step: 15,
                text: { Self.clock(Int($0)) })
        }
    }

    // MARK: Words

    /// "Now, 09:12 · today", "21:00 · yesterday", "09:12 · Tue 8 Dec".
    private var timeLine: String {
        let time = journal.timeWords(shownTime)
        if at == nil && day == journal.today { return "Now, \(time) \u{00B7} today" }
        return "\(time) \u{00B7} \(dayName)"
    }

    /// "13.5% · Rioja Reserva", "40 mg caffeine", or nil before a label is read.
    private var strengthLine: String? {
        let figure =
            if let abv { "\(journal.number(abv))%" } else if let caffeineMg { "\(journal.number(caffeineMg)) mg caffeine" } else {
                String?.none
            }
        guard let figure else { return nil }
        return [figure, readName].compactMap { $0 }.joined(separator: " \u{00B7} ")
    }

    private var dayName: String {
        if day == journal.today { return "today" }
        if day == journal.today.adding(days: -1) { return "yesterday" }
        return journal.dayWords(day)
    }

    /// "glass" or "glasses": the unit as the stepper shows it under the figure.
    private func unitWord(_ count: Double, of habit: Habit) -> String {
        let words = journal.amountWords(count, of: habit)
        return words.firstIndex(of: " ").map { String(words[words.index(after: $0)...]) } ?? words
    }

    private var confirmTitle: String {
        guard let habit else { return "" }
        return "Log \(journal.amountWords(amount, of: habit)) of \(habit.name)?"
    }

    static func clock(_ minutes: Int) -> String { String(format: "%02d:%02d", minutes / 60, minutes % 60) }

    // MARK: Time

    /// Today runs up to now; a past day to its last minute.
    private var latestMinute: Double {
        day == journal.today ? Double(journal.days.clockMinutes(of: journal.clock())) : 24 * 60 - 1
    }

    private func openTime() {
        minutes = min(Double(journal.days.clockMinutes(of: shownTime)), latestMinute)
        step = .time
    }

    private func pickTime() {
        if Int(minutes) != journal.days.clockMinutes(of: shownTime) {
            at = journal.days.start(of: day).addingTimeInterval(minutes * 60)
        }
        step = .amount
    }

    // MARK: Writes

    private func log(confirmed: Bool) async {
        saving = true
        defer { saving = false }
        let stamp = at ?? journal.defaultTime(on: day)
        guard
            let receipt = await journal.run(
                EntryLog.self,
                .init(habitId: habitID, quantity: amount, at: stamp, abv: abv, caffeineMg: caffeineMg),
                confirmed: confirmed)
        else { return }
        switch receipt.outcome {
        case .applied:
            journal.flashRow(habitID)
            entryID = receipt.refs.first { $0.collection == .activities }?.id
            savedAmount = amount
            savedAt = at
            savedAbv = abv
            savedCaffeineMg = caffeineMg
            if entryID != nil { step = .context }
        case .needsConfirm: confirming = true
        case .refused: break
        }
    }

    private func save() async {
        guard let entryID else { return }
        saving = true
        defer { saving = false }
        let input = EntryEdit.Input(
            entryId: entryID, quantity: amount != savedAmount ? amount : nil, at: at != savedAt ? at : nil,
            abv: Self.patch(abv, was: savedAbv), caffeineMg: Self.patch(caffeineMg, was: savedCaffeineMg))
        guard let receipt = await journal.run(EntryEdit.self, input, confirmed: true), receipt.outcome == .applied
        else { return }
        journal.flashRow(habitID)
        savedAmount = amount
        savedAt = at
        savedAbv = abv
        savedCaffeineMg = caffeineMg
        step = .context
    }

    private static func patch(_ now: Double?, was: Double?) -> Patch<Double> {
        if now == was { return .keep }
        return now.map { .set($0) } ?? .clear
    }

    /// The label's figure becomes this entry's own strength, written by the amount page's Log or Save.
    private func useStrength(_ read: LabelResult) {
        abv = read.fields.abv
        caffeineMg = read.fields.abv == nil ? read.fields.caffeineMg : nil
        readName = read.fields.name
        step = .amount
    }

    /// Close on the amount page: after a new log it still ends where "What was going on?" would.
    private func close() {
        if editing == nil, let entryID, exists == true { finish(entryID) } else { navigator.endFlow() }
    }

    /// The end of a new log: the mood question, as often as Settings asks for it. An edit never asks.
    private func finish(_ entryID: String) {
        if editing == nil, (app.settings?.moodPrompts ?? .never).asks {
            navigator.start(.mood(entryID: entryID))
        } else {
            navigator.endFlow()
        }
    }

    private func delete() async {
        guard let entryID else { return }
        saving = true
        defer { saving = false }
        let receipt = await journal.run(EntryDelete.self, .init(entryId: entryID), confirmed: true)
        if receipt?.outcome == .applied { navigator.endFlow() }
    }
}

extension MoodPromptPace {
    /// Rolled once per log made in the app; logs from widgets, Siri, the Watch and the Lock Screen never reach a
    /// flow, so they never ask.
    var asks: Bool {
        switch self {
        case .never: false
        case .oneInThree: Int.random(in: 0..<3) == 0
        case .always: true
        }
    }
}
