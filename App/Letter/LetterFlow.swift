import CoachPhone
import Engine
import Kit
import Store
import SwiftUI

/// The letter's confirm (`coach-kit-and-actions.md` 6.4): the period, what would be sent, "See everything sent", and
/// one primary, Send and write. Then the working page with Stop, then the saved letter. Nothing leaves before the tap.
/// The letter is written by a `LetterRun`, so leaving the flow lets it carry on and land in the thread.
struct LetterFlow: View {
    enum Step: Hashable { case confirm, everything, working, failed(String) }

    let asked: LetterSpan?
    /// Renders only: the page to draw and a smaller budget, so a trimmed period shows without a year of entries.
    private let budget: Int
    @State private var step: Step
    @State private var chosen: LetterSpan?
    @State private var payload: LetterPayload?
    @State private var built: LetterSpan?
    @State private var gateWords: String?
    @State private var run: LetterRun?
    /// What the checks left out of a letter that failed them.
    @State private var failedLines: [String] = []
    /// Drawn on the working page of a render, which has no run.
    @State private var idle = LongTurn(.letter)
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(PatternsModel.self) private var patterns
    @Environment(CoachCenter.self) private var coach
    @Environment(SettingsModel.self) private var settings
    @Environment(ConversationModel.self) private var conversation

    init(span: LetterSpan?) { self.init(span: span, step: .confirm) }

    init(span: LetterSpan?, step: Step, budget: Int = LetterPayload.budget, failedLines: [String] = []) {
        asked = span
        self.budget = budget
        _step = State(initialValue: step)
        _failedLines = State(initialValue: failedLines)
    }

    private var span: LetterSpan { chosen ?? asked ?? LetterSpan.usual(journal.today) }

    var body: some View {
        FlowSteps(step) { shown in
            switch shown {
            case .confirm: confirm
            case .everything: everything
            case .working: working
            case .failed(let words): failed(words)
            }
        }
        .task(id: span) { await build() }
        .onAppear { follow() }
        .onDisappear { run?.watched = false }
        .onChange(of: run?.end) { _, end in shown(end) }
        .onChange(of: run?.turn.running) { _, running in
            if running == false, run?.end == nil {
                run = nil
                if step == .working { step = .confirm }
            }
        }
    }

    private var running: Bool { run?.turn.running ?? false }

    // MARK: Confirm

    private var confirm: some View {
        let range = span.range(today: journal.today)
        let ready = payload != nil && built == span && payload?.isEmpty == false
        return FlowPage(
            "A letter about", eyebrow: "\(journal.dayWords(range.lowerBound)) to today",
            leave: FlowAction("Close") { navigator.endFlow() },
            primary: FlowAction("Send and write", enabled: ready && !running) { Task { await send() } }
        ) {
            VStack(alignment: .leading, spacing: Space.xl) {
                VStack(spacing: ChoiceRow.gap) {
                    ForEach(LetterSpan.allCases, id: \.self) { choice in
                        ChoiceRow(choice.name, selected: choice == span) {
                            chosen = choice
                            gateWords = nil
                        }
                    }
                }
                VStack(alignment: .leading, spacing: Space.xs) {
                    if let payload, built == span {
                        if payload.shortened {
                            Text("Covers \(journal.dayWords(payload.from)) to today. Earlier days don't fit.").type(TypeScale.bodyL)
                        }
                        Text(LetterWords.sends(payload)).type(TypeScale.bodyL, payload.isEmpty ? .muted : .text)
                    } else {
                        Text("Counting").type(TypeScale.bodyL, .muted)
                    }
                    if let gateWords { Text(gateWords).type(TypeScale.bodyL, .danger) }
                }
                if ready {
                    QuietButton("See everything sent") { step = .everything }
                        .accessibilityIdentifier("letter.everything")
                }
            }
        }
    }

    // MARK: See everything sent

    private var everything: some View {
        FlowPage(
            "Everything sent", eyebrow: payload.map { "\(journal.dayWords($0.from)) to today" },
            back: { step = .confirm }, leave: FlowAction("Close") { navigator.endFlow() }
        ) {
            if let payload {
                VStack(alignment: .leading, spacing: Space.xl) {
                    VStack(alignment: .leading, spacing: Space.xs) {
                        ForEach(Array(payload.habits.enumerated()), id: \.offset) { _, row in
                            Text("\(row.habit): \(row.total) \(row.unit), \(row.entries) entries on \(row.days) days")
                                .type(TypeScale.bodyL)
                        }
                    }
                    VStack(alignment: .leading, spacing: Space.xs) {
                        ForEach(Array(payload.months.enumerated()), id: \.offset) { _, month in
                            Text("\(month.month): \(month.entries) entries").type(TypeScale.body, .muted)
                        }
                    }
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text(LetterWords.notes(payload.counts, notesTicked: coach.consent.ticked(.notes))).type(TypeScale.bodyL)
                        Text("Each entry's day, time, habit\(coach.consent.ticked(.notes) ? ", amount and tags" : " and amount") go with it.").type(TypeScale.body, .muted)
                    }
                    let notes = payload.sentNotes
                    if !notes.isEmpty {
                        // Lazy: a year holds hundreds.
                        LazyVStack(alignment: .leading, spacing: Space.l) {
                            ForEach(notes.indices, id: \.self) { SentNoteRow(note: notes[$0]) }
                        }
                        .padding(Space.l)
                        .card(.pane)
                    }
                }
            }
        }
    }

    // MARK: Working

    private var working: some View {
        FlowPage(
            "Writing your letter", eyebrow: (run?.from ?? payload?.from).map { "\(journal.dayWords($0)) to today" },
            secondary: FlowAction("Stop") { run?.turn.stop() }
        ) {
            LongWorking(turn: run?.turn ?? idle)
        }
    }

    private func failed(_ words: String) -> some View {
        FlowPage(
            words, leave: FlowAction("Close") { navigator.endFlow() },
            primary: FlowAction("Try again") { step = .confirm }
        ) {
            VStack(alignment: .leading, spacing: Space.xs) {
                ForEach(failedLines, id: \.self) { Text($0).type(TypeScale.bodyL) }
            }
        }
    }

    // MARK: Work

    private func build() async {
        let range = span.range(today: journal.today)
        let entries = await journal.entries(from: range.lowerBound)
        let made = LetterPayload.build(
            span: span, today: journal.today, habits: journal.habits, entries: entries, dayNotes: journal.dayNotes,
            days: journal.days, withNotes: coach.consent.ticked(.notes), budget: budget)
        payload = made
        built = span
    }

    private func send() async {
        guard let payload, !payload.isEmpty else { return }
        let needs: Set<CoachArea> = payload.carriesNotes ? [.habits, .notes] : [.habits]
        let gate = await coach.gate(needs: needs)
        gateWords = LongGate.words(gate)
        guard gate == .open else { return }
        let context = PhoneTierContext(journal: journal, settings: settings, navigator: navigator)
        let value: WireValue = JSONValue.object(payload.json).wire
        let part = AttachedPart(.habits, value, count: LetterWords.sends(payload))
        run =
            LetterRun.start(
                payload: payload, part: part, coach: coach, context: context, patterns: patterns, conversation: conversation)
            ?? LetterRun.of(journal.uid)
        run?.watched = true
        step = .working
    }

    /// Picks up a letter this account started before the flow last closed: still writing, or ended unseen.
    private func follow() {
        guard let held = LetterRun.of(journal.uid) else { return }
        run = held
        held.watched = true
        if held.turn.running { step = .working }
        shown(held.end)
    }

    private func shown(_ end: LetterRun.End?) {
        switch end {
        case nil: return
        case .saved(let id):
            run?.dismiss()
            navigator.endFlow()
            navigator.open(.letter(id: id))
        case .failed(let words, let left):
            run?.dismiss()
            run = nil
            failedLines = LeftOut.lines(left)
            step = .failed(words)
        }
    }
}

/// One note as the letter sends it: its day and habit, its words, and the question it was asked with the answer.
private struct SentNoteRow: View {
    let note: LetterPayload.SentNote
    @Environment(JournalModel.self) private var journal

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xxs) {
            Text("\(journal.dayWords(note.day)) · \(note.habit ?? "Day note")").type(TypeScale.bodyS, .muted)
            if !note.text.isEmpty { Text(note.text).type(TypeScale.body) }
            if let question = note.question { Text(question).type(TypeScale.bodyS, .muted).padding(.top, Space.xxs) }
            if let answer = note.answer { Text(answer).type(TypeScale.body) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

/// A long turn at work: the lens and its last line.
struct LongWorking: View {
    let turn: LongTurn

    var body: some View { LensWorking(word: turn.lines.last ?? "Thinking") }
}

/// One saved letter: its period, its sections, what it rested on, and Share, Print, Copy and Delete.
struct LetterScreen: View {
    let letterID: String
    /// Renders only: what the checks left out, in place of the kept file.
    var left: [LeftOut]? = nil
    @State private var deleting = false
    @State private var kept: [LeftOut] = []
    @Environment(Navigator.self) private var navigator
    @Environment(PatternsModel.self) private var patterns
    @Environment(JournalModel.self) private var journal

    var body: some View {
        Page("Look back", back: { navigator.back() }) {
            if let letter = patterns.letters.first(where: { $0.id == letterID }) {
                content(letter)
            } else {
                Text("Letter deleted").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            }
        }
        .task(id: letterID) { kept = LettersLeftFile.read(journal)[letterID] ?? [] }
    }

    private func content(_ letter: SavedLetter) -> some View {
        let text = LetterWords.plain(letter, journal: journal)
        return VStack(alignment: .leading, spacing: 0) {
            Text(LetterWords.title(letter, journal: journal)).type(TypeScale.displayL).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: Space.xl) {
                ForEach(Array(letter.sections.enumerated()), id: \.offset) { _, section in
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text(section.heading).type(TypeScale.rowTitle).accessibilityAddTraits(.isHeader)
                        Text(section.body).type(TypeScale.bodyL).fixedSize(horizontal: false, vertical: true)
                    }
                }
                if !letter.toTest.isEmpty {
                    VStack(alignment: .leading, spacing: Space.s) {
                        Text("Worth trying").type(TypeScale.rowTitle).accessibilityAddTraits(.isHeader)
                        ForEach(Array(letter.toTest.enumerated()), id: \.offset) { _, item in
                            VStack(alignment: .leading, spacing: Space.xxs) {
                                Text(item.title).type(TypeScale.bodyL)
                                Text(item.why).type(TypeScale.body, .muted).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                VStack(alignment: .leading, spacing: Space.xxs) {
                    ForEach(LetterWords.receipt(letter, left: left ?? kept, journal: journal), id: \.self) { Text($0).type(TypeScale.body, .muted) }
                }
            }
            .padding(.top, Space.xl)
            VStack(alignment: .leading, spacing: 0) {
                ShareLink(item: text) {
                    Text("Share").type(TypeScale.rowTitle).frame(maxWidth: .infinity, minHeight: Sizes.hitTarget, alignment: .leading)
                }
                LinkRow("Print", chevron: false) { LetterPrint.print(text, title: LetterWords.title(letter, journal: journal)) }
                LinkRow("Copy", chevron: false) { UIPasteboard.general.string = text }
                LinkRow("Delete", ink: .danger, chevron: false) { deleting = true }
            }
            .padding(.top, Space.xxl)
        }
        .asks(
            "Delete this letter?", isPresented: $deleting,
            AskAnswer("Delete", danger: true) { patterns.deleteLetter(id: letter.id, journal: journal) })
    }
}

enum LetterPrint {
    @MainActor static func print(_ text: String, title: String) {
        let info = UIPrintInfo(dictionary: nil)
        info.jobName = title
        info.outputType = .general
        let controller = UIPrintInteractionController.shared
        controller.printInfo = info
        let formatter = UISimpleTextPrintFormatter(text: text)
        formatter.perPageContentInsets = UIEdgeInsets(top: 54, left: 54, bottom: 54, right: 54)
        controller.printFormatter = formatter
        controller.present(animated: true)
    }
}
