import Actions
import Engine
import Kit
import Store
import SwiftUI

/// The questions the coach has asked, first under About you.
struct CoachAsks: View {
    let open: (String) -> Void
    @Environment(JournalModel.self) private var journal

    var body: some View {
        let intake = journal.appState.intake
        if !intake.coachQuestions.isEmpty {
            RowGroup("From your coach") {
                ForEach(intake.coachQuestions, id: \.id) { q in
                    LinkRow(q.text, value: IntakeItem(q).words(intake.answers.first { $0.id == q.id }?.answer)) { open(q.id) }
                }
            }
        }
    }
}

/// What the coach keeps of the person, under About you: its notes and the check-ins it has set. Each opens alone, to take it
/// away.
struct CoachKeeps: View {
    let open: (String) -> Void
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        let state = journal.coachState
        if !state.album.isEmpty {
            RowGroup { LinkRow("Photos you've sent", value: "\(state.album.count)") { navigator.open(.photos) } }
        }
        if !state.memory.isEmpty {
            RowGroup("What your coach remembers") {
                ForEach(state.memory.reversed(), id: \.id) { note in LinkRow(note.note) { open(note.id) } }
            }
        }
        let coming = state.checkIns.filter { $0.at > journal.clock() }.sorted { $0.atMs < $1.atMs }
        if !coming.isEmpty {
            RowGroup("Check-ins") {
                ForEach(coming, id: \.atMs) { c in
                    LinkRow(c.text ?? "A check-in", value: "\(journal.dayWords(journal.days.day(containing: c.at))) \(journal.timeWords(c.at))") {
                        open("\(c.atMs)")
                    }
                }
            }
        }
    }
}

extension JournalModel {
    /// The coach's own questions not yet answered or passed over.
    var openQuestions: [CoachState.IntakeQuestion] {
        let said = Set(appState.intake.answers.map(\.id))
        return appState.intake.coachQuestions.filter { !said.contains($0.id) }
    }
}

/// The coach's open questions, a page each, from the card that asked them.
struct CoachQuestionsFlow: View {
    @Environment(JournalModel.self) private var journal

    var body: some View { Pages(asked: journal.openQuestions) }

    private struct Pages: View {
        /// As they stood when it opened: one answered here keeps its place.
        @State var asked: [CoachState.IntakeQuestion]
        @State private var at = 0
        @Environment(Navigator.self) private var navigator
        @Environment(JournalModel.self) private var journal
        @Environment(ConversationModel.self) private var conversation

        var body: some View {
            FlowSteps(at) { at in
                if asked.indices.contains(at) {
                    IntakePage(question: IntakeItem(asked[at]), given: nil, page: at, of: asked.count, back: { go(to: at - 1) }) { go(to: at + 1) }
                }
            }
            .onAppear { if asked.isEmpty { navigator.endFlow() } }
        }

        private func go(to next: Int) {
            if asked.indices.contains(next) { return at = next }
            navigator.endFlow()
            if next >= asked.count { tellTheCoach() }
        }

        /// Past the last one, the coach is told, so what they said goes into their kit and their plan.
        private func tellTheCoach() {
            Task {
                // The coach is sent what the listener holds, and must read these as answered.
                for _ in 0..<20 where journal.openQuestions.contains(where: { q in asked.contains { $0.id == q.id } }) {
                    try? await Task.sleep(for: .milliseconds(50))
                }
                let given = journal.appState.intake.answers.contains { a in !a.answer.skipped && asked.contains { $0.id == a.id } }
                if given { await conversation.send("I've answered your training questions.") }
            }
        }
    }
}

extension CoachState.PendingCheckIn {
    var at: Date { Date(timeIntervalSince1970: Double(atMs) / 1000) }
}

extension IntakeItem {
    /// A question of the coach's own, on the page the setup questions use.
    init(_ q: CoachState.IntakeQuestion) {
        self.init(id: q.id, title: q.text, kind: q.kind, text: q.text, choices: q.choices, low: q.low, high: q.high, unit: q.unit, lowWord: q.lowWord,
            highWord: q.highWord)
    }
}

/// One note or check-in, alone, with the way to take it away.
struct KeptPage: View {
    let id: String
    let close: () -> Void
    @Environment(JournalModel.self) private var journal

    static func holds(_ id: String, _ state: CoachState) -> Bool {
        state.memory.contains { $0.id == id } || state.checkIns.contains { "\($0.atMs)" == id }
    }

    var body: some View {
        if let note = journal.coachState.memory.first(where: { $0.id == id }) {
            let day = journal.dayWords(journal.days.day(containing: Date(timeIntervalSince1970: Double(note.atMs) / 1000)))
            FlowPage(note.note, eyebrow: "Noted \(day)", back: close, primary: FlowAction("Forget it") { forget(note.id) }) { EmptyView() }
        } else if let c = journal.coachState.checkIns.first(where: { "\($0.atMs)" == id }) {
            FlowPage(
                c.text ?? "A check-in", eyebrow: "\(journal.dayWords(journal.days.day(containing: c.at))) \(journal.timeWords(c.at))", back: close,
                primary: FlowAction("Cancel it") { cancel(c.atMs) }
            ) { EmptyView() }
        }
    }

    private func forget(_ note: String) {
        Task { await journal.run(CoachForget.self, .init(noteId: note)) }
        close()
    }

    private func cancel(_ at: Int64) {
        Task { await journal.run(CoachCheckInDrop.self, .init(at: at)) }
        close()
    }
}

/// What the person said they would do, on the plan: how far along it is, and letting it go. One done early stays until its day.
struct YouSaid: View {
    @Environment(JournalModel.self) private var journal

    var body: some View {
        let said = journal.commitmentsSaid.filter { $0.status == .open || $0.status == .kept && $0.by >= journal.today }
        if !said.isEmpty {
            VStack(alignment: .leading, spacing: Space.xs) {
                GroupLabel("You said")
                ForEach(said) { c in
                    AdaptiveRow(spacing: Space.m) {
                        VStack(alignment: .leading, spacing: Space.xxs) {
                            Text(c.what).type(TypeScale.rowTitle).fixedSize(horizontal: false, vertical: true)
                            Text(c.stands).type(TypeScale.bodyS, .muted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                        if c.status == .open {
                            QuietButton("Let go") { Task { await journal.run(CommitmentDrop.self, .init(commitmentId: c.id)) } }
                                .accessibilityLabel("Let go of \(c.what)")
                        }
                    }
                    .padding(.vertical, Space.xs)
                }
                if said.contains(where: { $0.status == .open && $0.countsWorkouts }) { OutsideWorkoutsRow(onlyToConnect: true) }
            }
            .padding(.top, Space.xl)
        }
    }
}

struct CommitmentSaid: Identifiable, Equatable {
    let id: String
    let what: String
    let status: CoachState.CommitStatus
    let by: DayKey
    /// "1 of 3, by Sun 27 Dec", "Kept, 3 of 3".
    let stands: String
    /// Workouts outside the plan count towards it, so it waits on Apple Health.
    let countsWorkouts: Bool
}

extension JournalModel {
    var commitmentsSaid: [CommitmentSaid] {
        let logs = sessionLogs.filter { !$0.isSnack }.map { logFact($0, days: days, today: today) }
        let workouts = unloggedWorkouts(coachState, logs)
        let done = logs + creditFacts(coachState, days: days)
        return coachState.commitments.compactMap { c in
            guard let by = DayKey(parsing: c.by) else { return nil }
            let now = commitmentStatus(c, done, workouts, now: clock(), days: days)
            let unit = switch c.measure {
            case .minutes: " minutes"
            case .km: " km"
            case .sessions, .workouts: ""
            }
            let have = "\(now.have) of \(c.target)\(unit)"
            let stands = switch now.status {
            case .open: "\(have), by \(by == today ? "today" : dayWords(by))"
            case .kept: "Kept, \(have)"
            case .broken: "Not kept, \(have)"
            }
            return CommitmentSaid(id: c.id, what: c.what, status: now.status, by: by, stands: stands, countsWorkouts: c.measure != .sessions)
        }
    }
}
