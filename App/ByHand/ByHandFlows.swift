import Actions
import Engine
import Kit
import Store
import SwiftUI

/// A note about one day (`DayNoteSet`; empty text clears it), on the pages an entry's note has. The day's note, if there
/// is one, opens for editing: a day has one note.
struct DayNoteFlow: View {
    let day: DayKey
    let start: NotePages.Step
    let reader: NoteReader

    /// Set once the store has answered whether the day has a note, so typing is never overwritten by one arriving late.
    @State private var known = false
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    /// `start` and `reader` open on a later page, for renders.
    init(day: DayKey, start: NotePages.Step = .note, reader: NoteReader = NoteReader()) {
        self.day = day
        self.start = start
        self.reader = reader
    }

    private var note: DayNote? { journal.dayNote(on: day) }

    var body: some View {
        Group {
            if note?.locked == true {
                FlowPage("This note can't be opened on this phone.", leave: FlowAction("Close") { navigator.endFlow() })
            } else if known || note != nil {
                NotePages(
                    title, prompt: "What made the day different", limit: DayNoteSet.maxLength, day: day, own: own,
                    opened: NoteDraft(note: note?.text ?? "", tags: note?.triggers ?? []), answered: note?.followUp, start: start,
                    reader: reader, delete: note == nil ? nil : { Task { await delete() } }, leave: { navigator.endFlow() }
                ) { draft, answer in
                    let input = DayNoteSet.Input(day: day.text, text: draft.note, tags: draft.note.isEmpty ? nil : draft.tags)
                    if await journal.save(DayNoteSet.self, input, answer) { navigator.endFlow() }
                }
            } else {
                FlowPage(title, leave: FlowAction("Close") { navigator.endFlow() })
            }
        }
        .task {
            // The stream may not have delivered the day's note yet; none after a moment is a new note.
            try? await Task.sleep(for: .milliseconds(400))
            known = true
        }
    }

    private var own: [String] {
        TriggerTree.own(
            journal.dayNotes.filter { $0.day != day.text }.map(\.triggers) + journal.entries.reversed().map(\.content.triggers))
    }

    /// "Anything different about today?", "about yesterday?", "about Tue 8 Dec?".
    private var title: String {
        let which = day == journal.today ? "today" : day == journal.today.adding(days: -1) ? "yesterday" : journal.dayWords(day)
        return "Anything different about \(which)?"
    }

    private func delete() async {
        if await journal.run(DayNoteSet.self, .init(day: day.text, text: ""))?.outcome == .applied { navigator.endFlow() }
    }
}

/// What the plan has for now, above a workout of their own: today's sessions, one owed and a movement snack.
private struct PlannedWorkouts: View {
    let mark: (String) -> Void
    @Environment(JournalModel.self) private var journal
    @Environment(SessionHost.self) private var host
    @Environment(Navigator.self) private var navigator

    var body: some View {
        if host.run == nil, journal.trainingProfile != nil {
            ForEach(journal.scheduled(count: 1), id: \.plan.key) { s in
                ChoiceRow("Start \(s.plan.title)", detail: "\(journal.timeWords(s.at)) \u{00B7} \(s.plan.minutes) min") {
                    host.prepare(s)
                    navigator.start(.player)
                }
                if let ref = s.ref { ChoiceRow("Mark \(s.plan.title) done") { mark(ref) } }
            }
            if let ref = journal.owedFirst, let owed = journal.closedSession(ref) {
                ChoiceRow("Make up \(owed.plan.title)", detail: "Owed from \(journal.dayWords(owed.day))") {
                    navigator.start(.plannedSession(ref: ref))
                }
            }
            ChoiceRow("Movement snack", detail: "Two-minute walk") {
                host.prepare(snackSession(), ref: nil)
                navigator.start(.player)
            }
            GroupLabel("Something else").padding(.top, Space.m)
        }
    }
}

/// A workout by hand: type, start and minutes, then distance and effort (`WorkoutLog`), then what will be logged.
struct WorkoutFlow: View {
    enum Step: Hashable { case kind, when, distance, effort, confirm, mark(String) }

    static let efforts = EffortWord.allCases.map { (words: $0.rawValue.capitalizedFirst, borg: Int64($0.borg)) }

    @State private var step: Step
    @State private var kind: String
    @State private var minutes: Double = 30
    /// Nil: it finished just now.
    @State private var start: Date?
    @State private var km: Double
    @State private var effort: Int64?
    @State private var saving = false
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look

    /// A later `start` with its answers, for renders.
    init(start: Step = .kind, kind: String = "run", km: Double = 0, effort: Int64? = nil) {
        _step = State(initialValue: start)
        _kind = State(initialValue: kind)
        _km = State(initialValue: km)
        _effort = State(initialValue: effort)
    }

    private var startTime: Date { start ?? journal.clock().addingTimeInterval(-minutes * 60) }
    private var hasDistance: Bool { kind != "strength" && kind != "other" }
    private var noun: String { kind == "other" ? "workout" : WorkoutLog.title(kind).lowercased() }
    private var leave: FlowAction { FlowAction("Close") { navigator.endFlow() } }

    var body: some View {
        FlowSteps(step) { step in
            switch step {
            case .kind: kindPage
            case .when: whenPage
            case .distance: distancePage
            case .effort: effortPage
            case .confirm: confirmPage
            case .mark(let ref): PlannedSessionFlow(ref: ref, at: .done)
            }
        }
    }

    private var kindPage: some View {
        FlowPage("What did you do?", page: 0, of: 4, leave: leave) {
            VStack(spacing: ChoiceRow.gap) {
                PlannedWorkouts { step = .mark($0) }
                ForEach(WorkoutLog.kinds, id: \.self) { k in
                    ChoiceRow(k == "other" ? "Other" : WorkoutLog.title(k)) {
                        kind = k
                        step = .when
                    }
                }
            }
        }
    }

    private var started: Binding<Date> { Binding(get: { startTime }, set: { start = min($0, journal.clock()) }) }

    private var whenPage: some View {
        FlowPage(
            "How long?", page: 1, of: 4, back: { step = .kind }, leave: leave,
            primary: FlowAction("Next") { step = hasDistance ? .distance : .effort }
        ) {
            VStack(spacing: Space.xxxl) {
                AmountStepper(
                    value: $minutes, unit: "minutes", in: 5...600, step: 5, text: { journal.number($0) })
                HStack(spacing: Space.s) {
                    Text("Started").type(TypeScale.bodyL, .muted)
                    DayPill(label: "The day it started", day: journal.day(of: started), through: journal.today)
                    TimePill(label: "The time it started", minutes: journal.minutes(of: started))
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var distancePage: some View {
        FlowPage(
            "How far?", page: 2, of: 4, back: { step = .when }, leave: leave,
            primary: FlowAction(km > 0 ? "Next" : "Skip") { step = .effort }
        ) {
            AmountStepper(
                value: $km, unit: "km", in: 0...(kind == "swim" ? 20 : 300), step: kind == "swim" ? 0.25 : 0.5,
                text: { $0 == 0 ? "0" : journal.number($0) })
        }
    }

    private var effortPage: some View {
        FlowPage(
            "How hard was it?", page: 3, of: 4, back: { step = hasDistance ? .distance : .when }, leave: leave
        ) {
            VStack(spacing: ChoiceRow.gap) {
                ForEach(Self.efforts, id: \.borg) { e in
                    ChoiceRow(e.words, selected: effort == e.borg ? true : nil) {
                        effort = e.borg
                        step = .confirm
                    }
                }
                ChoiceRow("Skip", quiet: true) {
                    effort = nil
                    step = .confirm
                }
            }
        }
    }

    private var confirmPage: some View {
        FlowPage(
            "Log a \(Int(minutes))-minute \(noun)?", page: 3, of: 4, back: { step = .effort }, leave: leave,
            primary: FlowAction("Log it", enabled: !saving) { Task { await log() } }
        ) {
            VStack(alignment: .leading, spacing: Space.m) {
                ForEach(facts, id: \.self) { Text($0).type(TypeScale.bodyL, .text) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// "Started 07:30, today", "5 km", "Hard".
    private var facts: [String] {
        let day = journal.days.day(containing: startTime)
        let dayName =
            day == journal.today
            ? "today" : day == journal.today.adding(days: -1) ? "yesterday" : journal.dayWords(day)
        var out = ["Started \(journal.timeWords(startTime)), \(dayName)"]
        if hasDistance && km > 0 { out.append("\(journal.number(km)) km") }
        if let e = Self.efforts.first(where: { $0.borg == effort }) { out.append(e.words) }
        return out
    }

    private func log() async {
        saving = true
        defer { saving = false }
        let input = WorkoutLog.Input(
            kind: kind, start: startTime, minutes: Int64(minutes), distanceM: hasDistance && km > 0 ? km * 1000 : nil,
            effort: effort)
        let receipt = await journal.run(WorkoutLog.self, input, confirmed: true)
        if receipt?.outcome == .applied { navigator.endFlow() }
    }
}
