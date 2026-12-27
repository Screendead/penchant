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

/// A weight by hand, in the units from Settings (`WeightLog`); tape measures on an optional second page.
struct WeightFlow: View {
    enum Step: Hashable { case weight, tape }

    @State private var step: Step
    @State private var value: Double?
    /// The first weight ever, typed: there is no figure to start a line from.
    @State private var typed = ""
    @State private var waist = ""
    @State private var neck = ""
    @State private var hips = ""
    @State private var saving = false
    @Environment(AppModel.self) private var app
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.health) private var health
    /// Health's access for body mass when the page opened: the card stays only for someone not yet asked.
    @State private var healthAtOpen: HealthAccess?
    @State private var fromHealth: BodyMassReading?

    /// `start` opens on the tape page, for renders.
    init(start: Step = .weight) { _step = State(initialValue: start) }

    private var units: MassUnits { app.settings?.units ?? .kilograms }
    private var perKg: Double { units == .pounds ? 1 / 0.45359237 : 1 }
    private var unitWord: String { units == .pounds ? "lb" : "kg" }
    private var last: WeighIn? { journal.weighIns.map(\.weighIn).max { $0.atMs < $1.atMs } }
    /// Health's body mass when it is newer than the last weigh-in.
    private var healthNewer: BodyMassReading? {
        guard let fromHealth else { return nil }
        guard let last else { return fromHealth }
        return fromHealth.at.timeIntervalSince1970 * 1000 > Double(last.atMs) ? fromHealth : nil
    }
    private var range: ClosedRange<Double> { (20 * perKg).rounded(.up)...(400 * perKg).rounded(.down) }
    /// The newest weight, Health's or the journal's, in the person's units to one decimal; nil before the first.
    private var start: Double? { (healthNewer?.kg ?? last?.kg).map { ($0 * perKg * 10).rounded() / 10 } }
    private var shown: Double? {
        if start != nil { return value ?? start }
        return cm(typed).flatMap { range.contains($0) ? ($0 * 10).rounded() / 10 : nil }
    }
    private var logIt: String { shown.map { "Log \(journal.number($0)) \(unitWord)" } ?? "Log" }

    var body: some View {
        FlowSteps(step) { step in
            switch step {
            case .weight: weightPage
            case .tape: tapePage
            }
        }
    }

    private var weightPage: some View {
        FlowPage(
            "What do you weigh?", page: 0, of: 2, leave: FlowAction("Close") { navigator.endFlow() },
            primary: FlowAction(logIt, enabled: shown != nil && !saving) { Task { await log() } },
            secondary: FlowAction("Add waist, neck and hips") { step = .tape }
        ) {
            VStack(spacing: Space.xxxl) {
                if let start {
                    AmountStepper(
                        value: Binding(get: { value ?? start }, set: { value = ($0 * 10).rounded() / 10 }), unit: unitWord,
                        in: range, step: 0.1, text: { journal.number($0) })
                } else {
                    KitField("Weight, \(unitWord)", text: $typed).startsTyping()
                        #if os(iOS)
                            .keyboardType(.decimalPad)
                        #endif
                }
                if let reading = healthNewer {
                    Text("Apple Health: \(journal.weightWords(kg: reading.kg, units: units)), \(dayWords(reading.at))")
                        .type(TypeScale.body, .muted).multilineTextAlignment(.center)
                } else if let last {
                    Text("Last: \(journal.weightWords(kg: last.kg, units: units)), \(lastDay(last))")
                        .type(TypeScale.body, .muted).multilineTextAlignment(.center)
                }
                if healthAtOpen == .notAsked {
                    HealthConnectCard(topic: .body) { Task { await readHealth() } }
                }
            }
            .frame(maxWidth: .infinity)
        }
        .task {
            let files = journal.healthFiles
            healthAtOpen = await health.access(.body, in: files)
            await readHealth()
            await health.refresh(files)
        }
    }

    private func readHealth() async {
        let reading = await health.latestBodyMass(in: journal.healthFiles)
        // The figure arriving is not a change the person made, so it does not roll.
        var quiet = Transaction()
        quiet.disablesAnimations = true
        withTransaction(quiet) { fromHealth = reading }
    }

    private var tapePage: some View {
        FlowPage(
            "Waist, neck and hips", page: 1, of: 2, back: { step = .weight },
            leave: FlowAction("Close") { navigator.endFlow() },
            primary: FlowAction(logIt, enabled: shown != nil && !saving && tapeValid) { Task { await log() } }
        ) {
            VStack(alignment: .leading, spacing: Space.l) {
                tapeField("Waist", $waist)
                tapeField("Neck", $neck)
                tapeField("Hips", $hips)
            }
        }
    }

    private func tapeField(_ name: String, _ text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text("\(name), cm").type(TypeScale.body, .muted)
            KitField("Not measured", text: text)
                #if os(iOS)
                    .keyboardType(.decimalPad)
                #endif
        }
    }

    private func cm(_ text: String) -> Double? {
        Double(text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "."))
    }

    /// Blank is "not measured"; a figure must be one the action takes.
    private var tapeValid: Bool {
        [waist, neck, hips].allSatisfy { t in
            t.trimmingCharacters(in: .whitespaces).isEmpty || cm(t).map { $0 > 0 && $0 <= 250 } == true
        }
    }

    private func lastDay(_ w: WeighIn) -> String { dayWords(Date(timeIntervalSince1970: Double(w.atMs) / 1000)) }

    private func dayWords(_ at: Date) -> String {
        let day = journal.days.day(containing: at)
        if day == journal.today { return "today" }
        if day == journal.today.adding(days: -1) { return "yesterday" }
        return journal.dayWords(day)
    }

    private func log() async {
        guard let shown else { return }
        saving = true
        defer { saving = false }
        let input = WeightLog.Input(value: shown, unit: units, waistCm: cm(waist), neckCm: cm(neck), hipsCm: cm(hips))
        let receipt = await journal.run(WeightLog.self, input)
        if receipt?.outcome == .applied { navigator.endFlow() }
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
