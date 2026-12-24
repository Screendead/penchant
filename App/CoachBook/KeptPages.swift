import Actions
import Engine
import Kit
import Store
import SwiftUI

/// What the coach keeps of the person, under About you: the questions it has asked, its notes and the check-ins it has set.
/// Each opens alone, to answer it or take it away.
struct CoachKeeps: View {
    let open: (String) -> Void
    @Environment(JournalModel.self) private var journal

    var body: some View {
        let intake = journal.appState.intake
        let state = journal.coachState
        if !intake.coachQuestions.isEmpty {
            RowGroup("From your coach") {
                ForEach(intake.coachQuestions, id: \.id) { q in
                    LinkRow(q.text, value: IntakeItem(q).words(intake.answers.first { $0.id == q.id }?.answer)) { open(q.id) }
                }
            }
        }
        if !state.memory.isEmpty {
            RowGroup("What your coach remembers") {
                ForEach(state.memory.reversed(), id: \.id) { note in LinkRow(note.note) { open(note.id) } }
            }
        }
        let coming = state.checkIns.filter { $0.at > journal.clock() }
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

extension CoachState.PendingCheckIn {
    var at: Date { Date(timeIntervalSince1970: Double(atMs) / 1000) }
}

extension IntakeItem {
    /// A question of the coach's own, on the page the setup questions use.
    init(_ q: CoachState.IntakeQuestion) {
        self.init(id: q.id, title: q.text, kind: q.kind, text: q.text, choices: q.choices, low: q.low, high: q.high, unit: q.unit)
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

/// What the person said they would do, on the plan: how far along it is, and letting it go.
struct YouSaid: View {
    @Environment(JournalModel.self) private var journal

    var body: some View {
        let open = journal.openCommitments
        if !open.isEmpty {
            VStack(alignment: .leading, spacing: Space.xs) {
                GroupLabel("You said")
                ForEach(open) { c in
                    AdaptiveRow(spacing: Space.m) {
                        VStack(alignment: .leading, spacing: Space.xxs) {
                            Text(c.what).type(TypeScale.rowTitle).fixedSize(horizontal: false, vertical: true)
                            Text(c.stands).type(TypeScale.bodyS, .muted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                        QuietButton("Let go") { Task { await journal.run(CommitmentDrop.self, .init(commitmentId: c.id)) } }
                            .accessibilityLabel("Let go of \(c.what)")
                    }
                    .padding(.vertical, Space.xs)
                }
            }
            .padding(.top, Space.xl)
        }
    }
}

struct OpenCommitment: Identifiable, Equatable {
    let id: String
    let what: String
    /// "1 of 3, by Sun 27 Dec".
    let stands: String
}

extension JournalModel {
    var openCommitments: [OpenCommitment] {
        let logs = sessionLogs.filter { !$0.isSnack }.map { logFact($0, days: days, today: today) }
        let outside = outsideWorkouts(coachState, logs)
        let done = logs + creditFacts(coachState, days: days)
        return coachState.commitments.compactMap { c in
            let stands = commitmentStatus(c, done, outside, now: clock(), days: days)
            guard stands.status == .open else { return nil }
            let unit = switch c.measure {
            case .minutes: " minutes"
            case .km: " km"
            case .sessions, .workouts: ""
            }
            let by = DayKey(parsing: c.by).map { $0 == today ? "today" : dayWords($0) } ?? c.by
            return OpenCommitment(id: c.id, what: c.what, stands: "\(stands.have) of \(c.target)\(unit), by \(by)")
        }
    }
}
