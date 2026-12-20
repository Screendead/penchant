import CoachPhone
import Engine
import Kit
import Store
import SwiftUI

/// The letter's confirm (`coach-kit-and-actions.md` 6.4): the period, what would be sent, "See everything sent", and
/// one primary, Send and write. Then the working page with Stop, then the saved letter. Nothing leaves before the tap.
struct LetterFlow: View {
    enum Step: Equatable { case confirm, everything, working, failed(String) }

    let asked: LetterSpan?
    /// Renders only: the page to draw and a smaller budget, so a trimmed period shows without a year of entries.
    private let budget: Int
    @State private var step: Step
    @State private var chosen: LetterSpan?
    @State private var payload: LetterPayload?
    @State private var built: LetterSpan?
    @State private var gateWords: String?
    @State private var turn = LongTurn(.letter)
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(PatternsModel.self) private var patterns
    @Environment(CoachCenter.self) private var coach
    @Environment(SettingsModel.self) private var settings

    init(span: LetterSpan?) { self.init(span: span, step: .confirm) }

    init(span: LetterSpan?, step: Step, budget: Int = LetterPayload.budget) {
        asked = span
        self.budget = budget
        _step = State(initialValue: step)
    }

    private var span: LetterSpan { chosen ?? asked ?? LetterSpan.usual(journal.today) }

    var body: some View {
        Group {
            switch step {
            case .confirm: confirm
            case .everything: everything
            case .working: working
            case .failed(let words): failed(words)
            }
        }
        .task(id: span) { await build() }
    }

    // MARK: Confirm

    private var confirm: some View {
        let range = span.range(today: journal.today)
        let ready = payload != nil && built == span && payload?.isEmpty == false
        return FlowPage(
            "A letter about", eyebrow: "\(journal.dayWords(range.lowerBound)) to today",
            leave: FlowAction("Close") { navigator.endFlow() },
            primary: FlowAction("Send and write", enabled: ready && !turn.running) { Task { await send() } }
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
                        if !payload.isEmpty {
                            Text("A big one: about a tenth of today's Claude time.").type(TypeScale.body, .muted)
                        }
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
                        Text("Each entry's day, time, habit, amount and tags go with it.").type(TypeScale.body, .muted)
                    }
                }
            }
        }
    }

    // MARK: Working

    private var working: some View {
        FlowPage(
            "Writing your letter", eyebrow: payload.map { "\(journal.dayWords($0.from)) to today" },
            secondary: FlowAction("Stop") { turn.stop() }
        ) {
            LongWorking(turn: turn)
        }
    }

    private func failed(_ words: String) -> some View {
        FlowPage(
            words, leave: FlowAction("Close") { navigator.endFlow() },
            primary: FlowAction("Try again") { step = .confirm })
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
        step = .working
        let context = PhoneTierContext(journal: journal, settings: settings, navigator: navigator)
        let part = AttachedPart(.habits, .object(Dictionary(payload.json.entries.map { ($0.key, $0.value.wire) }, uniquingKeysWith: { a, _ in a })), count: LetterWords.sends(payload))
        guard let outcome = await turn.run(coach: coach, context: context, parts: ["letter": part]) else {
            step = .confirm
            return
        }
        guard outcome.reason == .ok, let reply = LetterReply(outcome.reply) else {
            step = .failed(LetterWords.failure(outcome.reason))
            return
        }
        let letter = SavedLetter(
            id: UUID().uuidString, writtenAtMs: Self.ms(journal.clock()), fromMs: Self.ms(journal.days.start(of: payload.from)),
            toMs: Self.ms(journal.days.start(of: payload.to)), shortened: payload.shortened, counts: payload.counts,
            sections: reply.sections, toTest: reply.toTest, withheld: Int64(reply.withheld.count))
        patterns.saveLetter(letter, journal: journal)
        navigator.endFlow()
        navigator.open(.letter(id: letter.id))
    }

    private static func ms(_ date: Date) -> Int64 { Int64((date.timeIntervalSince1970 * 1000).rounded()) }
}

/// A long turn's working lines: what it is doing, the seconds since it started, in the thread's working style.
struct LongWorking: View {
    let turn: LongTurn
    @Environment(JournalModel.self) private var journal

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            ForEach(Array(turn.lines.enumerated()), id: \.offset) { Text($0.element).type(TypeScale.bodyL, .muted) }
            if let started = turn.startedAt {
                TimelineView(.periodic(from: started, by: 1)) { _ in
                    let seconds = WorkingWords.seconds(since: started, now: journal.clock())
                    Text("\(seconds) s").type(TypeScale.bodyS, .muted).monospacedDigit()
                        .accessibilityLabel("\(seconds) seconds")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// One saved letter: its period, its sections, what it rested on, and Share, Print, Copy and Delete.
struct LetterScreen: View {
    let letterID: String
    @State private var deleting = false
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
                    ForEach(LetterWords.receipt(letter, journal: journal), id: \.self) { Text($0).type(TypeScale.body, .muted) }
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
        .confirmationDialog("Delete this letter?", isPresented: $deleting, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { patterns.deleteLetter(id: letter.id, journal: journal) }
        }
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
