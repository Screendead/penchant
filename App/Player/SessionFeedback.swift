import Actions
import CoachPhone
import Engine
import Kit
import Store
import SwiftUI

/// After a session: the questions about it, one a page and none of them needed, then its debrief. Opened again, it goes
/// straight to the debrief, where the answers can be changed.
struct SessionFeedbackFlow: View {
    let logID: String
    var done: (() -> Void)? = nil
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(ConversationModel.self) private var conversation
    @State private var part: Part?
    @State private var older: SessionLog?

    private enum Part { case questions, changing, debrief }

    var body: some View {
        if let log = journal.sessionLogs.first(where: { $0.id == logID }) ?? older {
            let part = part ?? (SessionDebrief.said(log) || SessionDebrief.message(log, conversation) != nil ? .debrief : .questions)
            FlowSteps(part) { part in
                switch part {
                case .questions, .changing:
                    SessionQuestions(
                        log: log, changing: part == .changing,
                        leave: {
                            if part == .changing { return self.part = .debrief }
                            SessionDebrief.passOver(logID, journal)
                            close()
                        }
                    ) { feedback, note in
                        await journal.run(SessionFeedbackSave.self, .init(logID: logID, all: feedback, note: note))
                        self.part = .debrief
                    }
                case .debrief: DebriefPage(log: log, change: { self.part = .changing }, done: close)
                }
            }
        } else {
            FlowPage("That session isn’t there any more", leave: FlowAction("Close", action: close))
                .task { older = await journal.everySessionLog().first { $0.id == logID } }
        }
    }

    private func close() { (done ?? { navigator.endFlow() })() }
}

/// The questions, a page each, in the frozen app's words.
private struct SessionQuestions: View {
    let log: SessionLog
    let changing: Bool
    let leave: () -> Void
    let save: (SessionFeedback, String?) async -> Void
    @Environment(JournalModel.self) private var journal
    @Environment(CoachCenter.self) private var coach
    @Environment(\.look) private var look
    @State private var answers: SessionFeedback
    @State private var note: String
    @State private var at = 0
    @State private var saving = false

    enum Question: CaseIterable { case load, enjoy, steps, pain, blockers, next, note }

    init(log: SessionLog, changing: Bool, leave: @escaping () -> Void, save: @escaping (SessionFeedback, String?) async -> Void) {
        self.log = log
        self.changing = changing
        self.leave = leave
        self.save = save
        _answers = State(initialValue: log.feedback ?? SessionFeedback())
        _note = State(initialValue: log.note ?? "")
    }

    private var facts: SessionFacts { SessionFacts(log, pounds: journal.sessionPerson.inPounds) }
    private var questions: [Question] { Question.allCases.filter { $0 != .steps || !facts.exercises.isEmpty } }

    var body: some View {
        FlowSteps(at) { i in page(questions[i], i) }
    }

    @ViewBuilder private func page(_ question: Question, _ i: Int) -> some View {
        switch question {
        case .load:
            ask("The whole session", i, answered: answers.load != nil) {
                rows(LoadFeel.allCases, answers.load, FeedbackWords.load) { answers.load = $0 }
            }
        case .enjoy:
            ask("Did you enjoy it?", i, answered: answers.enjoy != nil) {
                VStack(spacing: Space.s) {
                    HStack(spacing: Space.xs) {
                        ForEach(1...5, id: \.self) { n in
                            Button { pick(answers.enjoy == n) { answers.enjoy = $0 ? nil : n } } label: {
                                Text("\(n)").type(TrainType.numeralM, answers.enjoy == n ? .onAccent : .text)
                                    .frame(maxWidth: .infinity, minHeight: 72)
                                    .background(answers.enjoy == n ? look.palette.accent.color : look.palette.surface.color, in: tile)
                                    .overlay(tile.strokeBorder(look.palette.outline.color, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(answers.enjoy == n ? .isSelected : [])
                        }
                    }
                    HStack {
                        Text("Not at all").type(TypeScale.body, .muted)
                        Spacer()
                        Text("Loved it").type(TypeScale.body, .muted)
                    }
                }
            }
        case .steps:
            let one = facts.exercises.count == 1
            ask(one ? "The exercise" : "Each exercise", i, answered: !answers.steps.isEmpty, waits: true) {
                VStack(alignment: .leading, spacing: Space.xl) { ForEach(facts.exercises) { exercise($0) } }
            }
        case .pain:
            ask("Did anything hurt?", i, answered: !answers.pain.isEmpty, waits: true) {
                chips(PainArea.allCases, $answers.pain, SessionFeedback.maxPain, FeedbackWords.pain)
            }
        case .blockers:
            ask("Did anything get in the way?", i, answered: !answers.blockers.isEmpty, waits: true) {
                chips(Blocker.allCases, $answers.blockers, SessionFeedback.maxBlockers, FeedbackWords.blocker)
            }
        case .next:
            ask("Next time?", i, answered: answers.next != nil) {
                rows([NextWish.less, .same, .more], answers.next, FeedbackWords.next) { answers.next = $0 }
            }
        case .note:
            FlowPage(
                coach.consent.given ? "Anything else for your coach?" : "Anything else to note?", eyebrow: facts.title, page: i, of: questions.count,
                back: { at = i - 1 }, leave: way,
                primary: FlowAction(changing || !coach.consent.given ? "Save" : "Send to your coach", enabled: said && !saving) { send() }
            ) {
                TextField("In your own words", text: $note, axis: .vertical).lineLimit(4...8).font(look.font(TypeScale.bodyL))
                    .padding(Space.l).background(look.palette.surface.color, in: tile)
                    .overlay(tile.strokeBorder(look.palette.outline.color, lineWidth: 1))
                    .onChange(of: note) { if note.count > 300 { note = String(note.prefix(300)) } }
            }
        }
    }

    private var said: Bool { changing || !answers.isEmpty || !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var tile: RoundedRectangle { RoundedRectangle(cornerRadius: look.corner(Radius.tile)) }

    /// Later: what was answered is kept, and with nothing answered the session goes on asking on Today.
    private var way: FlowAction {
        changing ? FlowAction("Close", action: leave) : FlowAction("Later") { said ? send() : leave() }
    }

    private func ask(
        _ title: String, _ i: Int, answered: Bool, waits: Bool = false, @ViewBuilder _ content: @escaping () -> some View
    ) -> some View {
        FlowPage(
            title, eyebrow: facts.title, page: i, of: questions.count, back: i == 0 ? nil : { at = i - 1 }, leave: way,
            primary: waits && answered || changing && answered ? FlowAction("Next") { at = i + 1 } : nil,
            secondary: answered ? nil : FlowAction("Skip") { at = i + 1 }, content: content)
    }

    /// Answering goes on to the next question; the same answer again takes it back.
    private func pick(_ again: Bool, _ set: (Bool) -> Void) {
        set(again)
        if !again { at += 1 }
    }

    private func rows<T: Hashable>(_ all: [T], _ now: T?, _ words: @escaping (T) -> String, _ set: @escaping (T?) -> Void) -> some View {
        VStack(spacing: ChoiceRow.gap) {
            ForEach(all, id: \.self) { v in ChoiceRow(words(v), selected: now == v) { pick(now == v) { set($0 ? nil : v) } } }
        }
    }

    private func chips<T: Hashable>(_ all: [T], _ chosen: Binding<[T]>, _ most: Int, _ words: @escaping (T) -> String) -> some View {
        WordFlow(spacing: Space.xs) {
            ForEach(all, id: \.self) { v in
                let on = chosen.wrappedValue.contains(v)
                PickChip(words: words(v), on: on) {
                    if on { chosen.wrappedValue.removeAll { $0 == v } } else if chosen.wrappedValue.count < most { chosen.wrappedValue.append(v) }
                }
            }
        }
    }

    private func exercise(_ e: SessionFacts.Exercise) -> some View {
        let now = answers.steps.first { $0.step == e.step }?.feel
        return VStack(alignment: .leading, spacing: Space.xs) {
            HStack(spacing: Space.s) {
                ExerciseFigure(figure: e.figure, animate: false).frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 0) {
                    Text(e.name).type(TypeScale.rowTitle)
                    if !e.done.isEmpty { Text(e.done).type(TypeScale.body, .muted) }
                }
            }
            .accessibilityElement(children: .combine)
            WordFlow(spacing: Space.xs) {
                ForEach(StepFeel.allCases, id: \.self) { feel in
                    PickChip(words: FeedbackWords.step(feel), on: now == feel) {
                        answers.steps.removeAll { $0.step == e.step }
                        if now != feel { answers.steps.append(StepFeedback(step: e.step, feel: feel)) }
                        answers.steps.sort { $0.step < $1.step }
                    }
                }
            }
        }
    }

    private func send() {
        guard !saving else { return }
        saving = true
        let words = note.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            await save(answers, words.isEmpty ? nil : words)
            saving = false
        }
    }
}

/// A word to turn on or off, one of several.
struct PickChip: View {
    let words: String
    let on: Bool
    let action: () -> Void
    @Environment(\.look) private var look

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: look.corner(Radius.pill))
        Button(action: action) {
            Text(words).type(TypeScale.label, on ? .onAccent : .text)
                .padding(.horizontal, Space.l).frame(minHeight: 48)
                .background(on ? look.palette.accent.color : look.palette.surface.color, in: shape)
                .overlay(shape.strokeBorder(on ? .clear : look.palette.outline.color, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .changes(on: on)
        .haptic(.pageTurn, trigger: on)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The words of each answer, for the questions and for what reads them back.
enum FeedbackWords {
    static func load(_ v: LoadFeel) -> String {
        switch v {
        case .easy: "Too easy"
        case .right: "About right"
        case .hard: "Too hard"
        }
    }

    static func step(_ v: StepFeel) -> String {
        switch v {
        case .easy: "Easy"
        case .right: "Right"
        case .hard: "Hard"
        case .pain: "Painful"
        }
    }

    static func pain(_ v: PainArea) -> String {
        switch v {
        case .upperBack: "Upper back"
        case .lowerBack: "Lower back"
        default: v.rawValue.capitalized
        }
    }

    static func blocker(_ v: Blocker) -> String {
        switch v {
        case .time: "Short on time"
        case .energy: "Low energy"
        case .sleep: "Poor sleep"
        case .motivation: "Not in the mood"
        case .soreness: "Still sore"
        case .illness: "Unwell"
        case .stress, .kit, .space, .weather: v.rawValue.capitalized
        }
    }

    static func next(_ v: NextWish) -> String {
        switch v {
        case .less: "Less"
        case .same: "The same"
        case .more: "More"
        }
    }

    /// "About right", "Enjoyed it 4 of 5", "Push-up: hard", "Hurt: knee", "Short on time", "Next time: the same".
    static func phrases(_ f: SessionFeedback, name: (Int) -> String?) -> [String] {
        var out = [f.load.map(load), f.enjoy.map { "Enjoyed it \($0) of 5" }].compactMap(\.self)
        out += f.steps.compactMap { s in name(s.step).map { "\($0): \(step(s.feel).lowercased())" } }
        if !f.pain.isEmpty { out.append("Hurt: \(f.pain.map { pain($0).lowercased() }.joined(separator: ", "))") }
        out += f.blockers.map(blocker)
        if let n = f.next { out.append("Next time: \(next(n).lowercased())") }
        return out
    }
}

/// The morning after: how the body feels, and whether that moves the plan.
struct MorningCheckFlow: View {
    let logID: String
    var done: (() -> Void)? = nil
    @Environment(Navigator.self) private var navigator
    @Environment(\.walkThroughStep) private var step
    @Environment(JournalModel.self) private var journal
    @State private var felt: Felt?
    @State private var eased = false
    @State private var saving = false

    static let choices: [(felt: Felt, words: String, detail: String)] = [
        (.good, "Good", "Fresh, ready for more."),
        (.fine, "Fine", "Back to how I felt before. Soreness only in the muscles you trained counts as fine."),
        (.drained, "Drained", "More tired than I’d expect from it."),
        (.worse, "Worse", "More exhausted, foggy, unwell, or sore all over."),
    ]

    var body: some View {
        if eased {
            FlowPage("Your plan eases back from tomorrow", centered: true, primary: FlowAction("Close", action: close))
        } else {
            FlowPage(
                "How do you feel today?", eyebrow: journal.sessionLogs.first { $0.id == logID }.map { "Compared with before \(journal.sessionTitle($0))" },
                page: step?.page ?? 0, of: step?.pages ?? 1, back: step?.back, leave: WalkThroughStep.leave(step, done: close),
                primary: FlowAction("Save", enabled: felt != nil && !saving, action: save)
            ) {
                VStack(spacing: ChoiceRow.gap) {
                    ForEach(Self.choices, id: \.felt) { choice in
                        ChoiceRow(choice.words, detail: choice.detail, selected: felt == choice.felt) { felt = choice.felt }
                    }
                }
            }
        }
    }

    private func save() {
        guard let felt, !saving else { return }
        saving = true
        Task {
            let was = journal.programmeWeek
            await journal.run(SessionMorningCheck.self, .init(logID: logID, felt: felt))
            for _ in 0..<20 where journal.sessionLogs.first(where: { $0.id == logID })?.feltNextDay != felt { try? await Task.sleep(for: .milliseconds(50)) }
            saving = false
            if let was, let now = journal.programmeWeek, now < was { eased = true } else { close() }
        }
    }

    private func close() { (done ?? { navigator.endFlow() })() }
}

extension JournalModel {
    /// The table programme's week as the logs leave it; nil with no plan.
    var programmeWeek: Int? { trainingProfile.map { trainState(profile: $0, logs: sessionLogs, now: clock(), days: days).week } }
}
