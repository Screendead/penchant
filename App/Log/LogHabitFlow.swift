import Actions
import Engine
import Kit
import Store
import SwiftUI

/// The amount and the time of one habit's new entry.
struct LogHabitFlow: View {
    let habitID: String
    let day: DayKey
    let start: EntryPages.Step
    let read: LabelResult?

    /// `start` opens on a later page and `read` with a label already read, for renders.
    init(habitID: String, day: DayKey, start: EntryPages.Step = .amount, read: LabelResult? = nil) {
        self.habitID = habitID
        self.day = day
        self.start = start
        self.read = read
    }

    var body: some View { EntryPages(habitID: habitID, day: day, editing: nil, start: start, read: read) }
}

/// The pages of one entry, new or existing: its amount, with its time and strength under it. A new entry closes on
/// Log; an existing one also has what was going on, and Delete.
struct EntryPages: View {
    enum Step: Hashable { case amount, time, day, context, strength, feelings }

    let habitID: String
    /// The entry the flow opened on; nil while logging a new one.
    let editing: Entry?

    @State private var step: Step
    @State private var day: DayKey
    /// Nil: now, or a past day's default stamp.
    @State private var at: Date?
    @State private var amount: Double
    @State private var minutes = 0
    /// The entry's own strength; it wins over the habit's.
    @State private var abv: Double?
    @State private var caffeineMg: Double?
    /// The drink's name from the label.
    @State private var readName: String?
    /// What was going on and how it felt, for an entry not saved yet.
    @State private var context = NoteDraft()
    @State private var answer: NoteFollowUp.Input?
    @State private var felt: MoodDraft?
    /// The mood its feelings page opened on; nil when it had none, though it has one as soon as a feeling is touched.
    @State private var opensMood: String?
    @State private var saving = false
    @State private var confirming = false
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(AppModel.self) private var app

    private let wasAmount: Double

    init(
        habitID: String, day: DayKey, editing: Entry?, amount: Double = 1, start: Step = .amount, read: LabelResult? = nil
    ) {
        self.habitID = habitID
        self.editing = editing
        wasAmount = amount
        _day = State(initialValue: day)
        _step = State(initialValue: start)
        _amount = State(initialValue: amount)
        _at = State(initialValue: editing?.createdAt.date)
        _abv = State(initialValue: read?.fields.abv ?? editing?.content.abv)
        _caffeineMg = State(initialValue: read?.fields.caffeineMg ?? editing?.content.caffeineMg)
        _readName = State(initialValue: read?.fields.name)
    }

    private var habit: Habit? { journal.habit(habitID) }
    private var changed: Bool {
        amount != wasAmount || at != editing?.createdAt.date || abv != editing?.content.abv
            || caffeineMg != editing?.content.caffeineMg
    }
    private var shownTime: Date { at ?? journal.defaultTime(on: day) ?? journal.clock() }
    private var leave: FlowAction { FlowAction("Close") { navigator.endFlow() } }

    var body: some View {
        FlowSteps(step) { step in
            if let habit {
                switch step {
                case .amount: amountPage(habit)
                case .time: timePage
                case .day: dayPage
                case .context:
                    if let editing {
                        WhatWasGoingOn(
                            entryID: editing.id, opened: journal.entry(editing.id) ?? editing, back: { self.step = .amount },
                            done: { self.step = .amount })
                    } else {
                        WhatWasGoingOnNew(habit: habit, at: shownTime, opened: context, back: { self.step = .amount }) { draft, answered in
                            context = draft
                            answer = answered
                            self.step = .amount
                        }
                    }
                case .feelings: feelingsPage(habit)
                case .strength:
                    StrengthFlow(
                        target: .amount(habitID: habitID, day: day), name: habit.name, one: habit.oneWord,
                        category: habit.category, set: ownStrength, usual: habit.strength.map(StrengthInput.init),
                        back: { self.step = .amount }, done: useStrength)
                }
            } else {
                FlowPage("That habit isn't there any more.", leave: leave)
            }
        }
        .onAppear { minutes = min(journal.days.clockMinutes(of: shownTime), latestMinute ?? 1439) }
        .onChange(of: editing.map { journal.entry($0.id) != nil }) { was, now in
            // Undo on the bar took the entry back.
            if was == true, now == false { navigator.endFlow() }
        }
        .asks(
            confirmTitle, isPresented: $confirming,
            AskAnswer("Log \(habit.map { journal.amountWords(amount, of: $0) } ?? "")") { Task { await log(confirmed: true) } })
    }

    // MARK: Pages

    private func amountPage(_ habit: Habit) -> some View {
        let words = journal.amountWords(amount, of: habit)
        let primary =
            editing == nil
            ? FlowAction("Log \(words)", enabled: !saving) { Task { await log(confirmed: false) } }
            : FlowAction("Save \(words)", enabled: changed && !saving) { Task { await save() } }
        let secondary =
            editing == nil ? nil : FlowAction("Delete", enabled: !saving, ink: .danger) { Task { await delete() } }
        let entry = editing.map { journal.entry($0.id) ?? $0 }
        let question = habit.countedAs.map { "How many \($0)?" } ?? "How much \(habit.name.lowercased())?"
        return FlowPage(question, leave: leave, primary: primary, secondary: secondary) {
            VStack(spacing: Space.xxl) {
                AmountStepper(
                    value: $amount, unit: journal.unitWord(amount, of: habit), in: min(counted(habit) ? 1 : 0.1, amount)...max(10_000, amount),
                    step: tens(habit) ? 5 : counted(habit) ? 1 : 0.5, text: { journal.number($0) })
                VStack(spacing: 0) {
                    LinkRow("Time", value: timeLine) { openTime() }
                    if habit.strength != nil || ownStrength != nil || StrengthKind(habit.category) != nil {
                        LinkRow("Strength", value: strengthLine(habit)) { step = .strength }
                    }
                    if let editing, let (mealID, item) = journal.food(of: editing.id) {
                        LinkRow(item.name, value: MealWords.figures([MealItemInput(item)], journal: journal)) { navigator.start(.mealEdit(id: mealID)) }
                    }
                    if let entry, journal.food(of: entry.id) == nil, journal.chosen.contains(.food), journal.isEaten(habitID) {
                        LinkRow("Add food") { navigator.start(.entryFood(id: entry.id)) }
                    }
                    LinkRow("What was going on", value: entry.map(contextLine) ?? contextLine(context.tags, context.note, context.urge)) { step = .context }
                    if journal.tracksMood {
                        LinkRow("How did you feel?", value: feltLine(entry)) {
                            opensMood = mood(entry)?.id
                            step = .feelings
                        }
                    }
                }
                if let asked = entry?.content.followUp {
                    VStack(alignment: .leading, spacing: Space.xxs) {
                        Text(asked.question).type(TypeScale.bodyS, .muted)
                        Text(asked.answer).type(TypeScale.body)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(Space.l)
                    .card()
                }
            }
        }
    }

    /// The mood this entry's page gave, or the one asked after it.
    private func mood(_ entry: Entry?) -> Mood? {
        entry.flatMap { entry in
            journal.moods.last { if case .log(let log)? = $0.content { log.activityID == entry.id } else { false } }
        }
    }

    private func feltLine(_ entry: Entry?) -> String? {
        if entry == nil { return felt.map { $0.cantSay ? "Can\u{2019}t say" : $0.feelings.map(MoodStrength.says).joined(separator: " and ") } }
        guard case .log(let log)? = mood(entry)?.content else { return nil }
        return MoodStrength.says(log).joined(separator: " and ")
    }

    @ViewBuilder private func feelingsPage(_ habit: Habit) -> some View {
        let purpose: MoodPages.Purpose =
            if let editing {
                opensMood.map { .edit($0) } ?? .log(via: .entrySheet, entryID: editing.id, at: editing.createdAt.date)
            } else {
                .draft(felt, keep: { felt = $0 })
            }
        MoodPages(purpose, about: [MoodAbout.habit(habit.id)], back: { step = .amount }, done: { step = .amount })
    }

    private var timePage: some View {
        FlowPage(
            "What time?", back: { step = .amount }, leave: leave, primary: FlowAction("Done") { pickTime() }
        ) {
            VStack(spacing: Space.xl) {
                HStack(spacing: 0) {
                    DayArrow(forward: false) { move(to: day.adding(days: -1)) }
                    Button { step = .day } label: {
                        Text(day == journal.today ? "Today" : journal.dayWords(day)).type(TypeScale.rowTitle)
                            .frame(maxWidth: .infinity, minHeight: Sizes.hitTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(SkinPress(.linkRow))
                    .accessibilityHint("Pick a day")
                    DayArrow(forward: true) { move(to: day.adding(days: 1)) }
                        .disabled(day >= journal.today)
                        .opacity(day >= journal.today ? 0 : 1)
                }
                TimeDial(
                    minutes: $minutes, limit: latestMinute, now: latestMinute,
                    beads: journal.beads(on: day).filter { $0.id != editing?.id })
            }
        }
    }

    private var dayPage: some View {
        FlowPage("Which day?", back: { step = .time }, leave: leave) {
            DayPicker(day: day) { picked in
                move(to: picked)
                step = .time
            }
            .frame(height: 560)
            .padding(.horizontal, -Space.gutter)
        }
    }

    // MARK: Words

    /// "Now, 09:12", "21:00, yesterday".
    private var timeLine: String {
        let time = journal.timeWords(shownTime)
        return at == nil && day == journal.today ? "Now, \(time)" : "\(time), \(journal.nearDayWords(day))"
    }

    /// "13.5%, Rioja Reserva", "40 mg caffeine", the habit's own figure, or "None".
    private func strengthLine(_ habit: Habit) -> String {
        if let own = journal.strengthFigure(abv: abv, caffeineMg: caffeineMg) {
            return [own, readName].compactMap { $0 }.joined(separator: ", ")
        }
        return journal.strengthFigure(abv: habit.strength?.abv, caffeineMg: habit.strength?.caffeineMg) ?? "None"
    }

    private var ownStrength: StrengthInput? {
        if let abv { return StrengthInput(unit: StrengthUnit.ukUnit.rawValue, abv: abv) }
        return caffeineMg.map { StrengthInput(unit: StrengthUnit.mg.rawValue, caffeineMg: $0) }
    }

    private func contextLine(_ entry: Entry) -> String? {
        contextLine(entry.content.triggers, entry.content.note ?? "", entry.content.urge)
    }

    private func contextLine(_ tags: [String], _ note: String, _ urge: Int64?) -> String? {
        let words = tags.map(TriggerTree.short) + [note].filter { !$0.isEmpty } + [urge.map { "urge \($0) of \(Limits.maxUrge)" }].compactMap { $0 }
        return words.isEmpty ? nil : words.joined(separator: ", ")
    }

    private var confirmTitle: String {
        guard let habit else { return "" }
        return "Log \(amountPhrase(journal.number(amount), unit: journal.unitWord(amount, of: habit), name: habit.name))?"
    }

    // MARK: Amount

    /// Times, puffs and minutes step by one; cups and glasses by halves. Any amount can be typed.
    private func counted(_ habit: Habit) -> Bool { [.time, .puff, .minute].contains(habit.unit) }

    /// A habit usually logged in tens steps by fives.
    private func tens(_ habit: Habit) -> Bool {
        let recent = journal.entries.reversed().lazy.filter { $0.viceID == habit.id }.prefix(20).map(journal.amount(of:)).sorted()
        return !recent.isEmpty && recent[recent.count / 2] >= 10
    }

    // MARK: Time

    /// Today runs up to now; a past day to its end.
    private var latestMinute: Int? {
        day == journal.today ? journal.days.clockMinutes(of: journal.clock()) : nil
    }

    private func openTime() {
        minutes = min(journal.days.clockMinutes(of: shownTime), latestMinute ?? 1439)
        step = .time
    }

    private func move(to next: DayKey) {
        guard next <= journal.today else { return }
        day = next
        minutes = min(minutes, latestMinute ?? 1439)
    }

    private func pickTime() {
        let same = minutes == journal.days.clockMinutes(of: shownTime) && day == journal.days.day(containing: shownTime)
        if !same { at = journal.time(minutes, on: day) }
        step = .amount
    }

    // MARK: Writes

    private func log(confirmed: Bool) async {
        saving = true
        defer { saving = false }
        guard
            let receipt = await journal.run(
                EntryLog.self,
                .init(
                    habitId: habitID, quantity: amount, at: at ?? journal.defaultTime(on: day),
                    tags: context.tags.isEmpty ? nil : context.tags, note: context.note.isEmpty ? nil : context.note, urge: context.urge,
                    abv: abv, caffeineMg: caffeineMg),
                confirmed: confirmed)
        else { return }
        switch receipt.outcome {
        case .applied:
            journal.flashRow(habitID)
            if let id = receipt.refs.first(where: { $0.collection == .activities })?.id { await saveRest(id) }
            if felt == nil { navigator.askMood(after: receipt, of: habitID, in: journal, settings: app.settings) } else { navigator.endFlow() }
        case .needsConfirm: confirming = true
        case .refused: break
        }
    }

    /// The answer and the feelings given before the entry had an id. Its Undo takes the feelings back too.
    private func saveRest(_ id: String) async {
        if var answer {
            answer.entryId = id
            _ = await journal.quietly(NoteFollowUp.self, answer)
        }
        guard let felt, let entry = await journal.entry(byID: id) else { return }
        let input = MoodNew.Input(felt, entryID: id, via: .entrySheet, at: entry.createdAt.date)
        if let made = await journal.quietly(MoodNew.self, input) { journal.alsoUndoes(made.undo) }
    }

    private func save() async {
        guard let editing else { return }
        saving = true
        defer { saving = false }
        let input = EntryEdit.Input(
            entryId: editing.id, quantity: amount != wasAmount ? amount : nil,
            at: at != editing.createdAt.date ? at : nil, abv: Self.patch(abv, was: editing.content.abv),
            caffeineMg: Self.patch(caffeineMg, was: editing.content.caffeineMg))
        guard await journal.run(EntryEdit.self, input, confirmed: true)?.outcome == .applied else { return }
        journal.flashRow(habitID)
        navigator.endFlow()
    }

    private static func patch(_ now: Double?, was: Double?) -> Patch<Double> {
        if now == was { return .keep }
        return now.map { .set($0) } ?? .clear
    }

    /// This entry's own strength, written by the amount page's Log or Save.
    private func useStrength(_ answer: StrengthAnswer) {
        abv = answer.strength?.abv
        caffeineMg = answer.strength?.caffeineMg
        readName = answer.name
        step = .amount
    }

    private func delete() async {
        guard let editing else { return }
        saving = true
        defer { saving = false }
        let receipt = await journal.run(EntryDelete.self, .init(entryId: editing.id), confirmed: true)
        if receipt?.outcome == .applied { navigator.endFlow() }
    }
}

extension Navigator {
    /// The end of a log made in a flow: the mood question, as often as Settings asks for it, else the way out.
    func askMood(after receipt: ActionReceipt, of habitID: String, in journal: JournalModel, settings: SettingsModel?) {
        if let question = moodQuestion(after: receipt, of: habitID, journal, settings) { start(question) } else { endFlow() }
    }

    /// The same after a log in one tap on a page, unless the person has already opened something else.
    func askMoodInPassing(after receipt: ActionReceipt?, of habitID: String, in journal: JournalModel, settings: SettingsModel?) async {
        // The tile's count rolls first: the page covers it, and a covered window stops drawing half way through the roll.
        try? await Task.sleep(for: .milliseconds(Durations.tallyRoll))
        if flow == nil, coach == nil, let question = moodQuestion(after: receipt, of: habitID, journal, settings) { start(question) }
    }

    private func moodQuestion(
        after receipt: ActionReceipt?, of habitID: String, _ journal: JournalModel, _ settings: SettingsModel?
    ) -> FlowRoute? {
        guard let receipt, receipt.outcome == .applied, journal.tracksMood, let id = receipt.refs.first(where: { $0.collection == .activities })?.id,
            let odds = settings?.moodPrompts.drawn
        else { return nil }
        let now = journal.clock()
        MoodAsks.add(MoodAsk(id: ActionContext.firestoreID(), kind: .entry, promptedAt: now, until: now, odds: odds, entryID: id, habitID: habitID), journal)
        return .mood(entryID: id)
    }
}

extension Navigator {
    /// "What was going on?" for an entry the bar has just named.
    func askAbout(_ entryID: String, _ journal: JournalModel) {
        journal.dismissOffer()
        start(.entryNote(id: entryID))
    }
}

extension MoodPromptPace {
    /// Rolled once per log made in the app; logs from widgets, Siri, the Watch and the Lock Screen open no page, and
    /// the coach has its own way of asking.
    /// The chance it had when it asks, which patterns weigh the mood by; nil when this log is not followed by it.
    var drawn: Double? {
        switch self {
        case .never: nil
        case .oneInThree: Int.random(in: 0..<3) == 0 ? 1.0 / 3 : nil
        case .always: 1
        }
    }
}
