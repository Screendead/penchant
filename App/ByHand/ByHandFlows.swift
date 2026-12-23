import Actions
import Kit
import Store
import SwiftUI

/// A note about one day (`DayNoteSet`; empty text clears it), with its tags on a second page. The day's note, if
/// there is one, opens for editing: a day has one note.
struct DayNoteFlow: View {
    enum Step: Hashable { case text, tags }

    static let maxTags = 10
    static let starters = ["Work", "Stress", "Tired", "With friends", "Out", "Slept badly", "Unwell", "Travel"]

    let day: DayKey

    @State private var step: Step
    @State private var text = ""
    @State private var tags: [String] = []
    @State private var newTag = ""
    /// Set once the day's note (or its absence) has filled the page; later updates never overwrite typing.
    @State private var seeded = false
    @State private var saving = false
    @FocusState private var focused: Bool
    @FocusState private var tagFocused: Bool
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look

    /// `start` opens on the tags page, for renders.
    init(day: DayKey, start: Step = .text) {
        self.day = day
        _step = State(initialValue: start)
    }

    private var note: DayNote? { journal.dayNote(on: day) }
    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var left: Int { DayNoteSet.maxLength - text.utf16.count }
    private var changed: Bool { trimmed != (note?.text ?? "") || tags != (note?.triggers ?? []) }
    private var canSave: Bool { !saving && !trimmed.isEmpty && changed && left >= 0 && note?.locked != true }
    private var leave: FlowAction { FlowAction("Close") { navigator.endFlow() } }
    private var save: FlowAction { FlowAction("Save note", enabled: canSave) { Task { await write(trimmed) } } }

    var body: some View {
        FlowSteps(step) { step in
            switch step {
            case .text: textPage
            case .tags: tagsPage
            }
        }
        .onChange(of: note, initial: true) { _, note in seed(note) }
        .task {
            // The stream may not have delivered the day's note yet; an empty page after a moment is a new note.
            try? await Task.sleep(for: .milliseconds(400))
            if !seeded {
                seeded = true
                if step == .text { focused = true }
            }
        }
    }

    private var textPage: some View {
        FlowPage(
            title, page: 0, of: 2, leave: leave, primary: save,
            secondary: note == nil
                ? nil : FlowAction("Delete note", enabled: !saving, ink: .danger) { Task { await write("") } }
        ) {
            VStack(alignment: .trailing, spacing: Space.s) {
                let shape = RoundedRectangle(cornerRadius: look.corner(Radius.card))
                TextField("What happened?", text: $text, axis: .vertical)
                    .font(look.font(TypeScale.bodyL))
                    .lineLimit(6...)
                    .focused($focused)
                    .padding(Space.l)
                    .background(look.palette.surface.color, in: shape)
                    .overlay(shape.strokeBorder(look.palette.outline.color, lineWidth: 1))
                if left < 200 {
                    Text(left >= 0 ? "\(left) left" : "\(-left) too many")
                        .type(TypeScale.body, left >= 0 ? .muted : .danger)
                }
                LinkRow(tags.isEmpty ? "Add tags" : "Tags", value: tags.isEmpty ? nil : tags.joined(separator: ", ")) {
                    focused = false
                    step = .tags
                }
            }
        }
    }

    private var tagsPage: some View {
        FlowPage(
            "What was going on?", page: 1, of: 2, back: { step = .text }, leave: leave, primary: save
        ) {
            VStack(alignment: .leading, spacing: Space.xl) {
                WordFlow(spacing: Space.xs) {
                    ForEach(choices, id: \.self) { tag in
                        let on = tags.contains(tag)
                        WordChip(tag, selected: on) { toggle(tag) }
                            .disabled(!on && tags.count >= Self.maxTags)
                    }
                }
                .changes(on: tags)
                KitField("New tag", text: $newTag)
                    .focused($tagFocused)
                    .submitLabel(.done)
                    .onSubmit(addNewTag)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// The note's tags, then the person's most used across entries and day notes, then a few plain starters.
    private var choices: [String] {
        var counts: [String: Int] = [:]
        for e in journal.entries { for t in e.content.triggers { counts[t, default: 0] += 1 } }
        for n in journal.dayNotes where n.day != day.text { for t in n.triggers { counts[t, default: 0] += 1 } }
        let used = counts.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.map(\.key)
        var list: [String] = []
        for tag in tags + used.prefix(8) + Self.starters
        where !list.contains(where: { $0.caseInsensitiveCompare(tag) == .orderedSame }) {
            list.append(tag)
        }
        return Array(list.prefix(max(12, tags.count)))
    }

    /// "Note for today", "Note for yesterday", "Note for Tue 8 Dec".
    private var title: String {
        if day == journal.today { return "Note for today" }
        if day == journal.today.adding(days: -1) { return "Note for yesterday" }
        return "Note for \(journal.dayWords(day))"
    }

    private func seed(_ note: DayNote?) {
        guard let note, !seeded || (text.isEmpty && tags.isEmpty) else { return }
        seeded = true
        text = note.text
        tags = note.triggers
    }

    private func toggle(_ tag: String) {
        if let i = tags.firstIndex(of: tag) {
            tags.remove(at: i)
        } else if tags.count < Self.maxTags {
            tags.append(tag)
        }
    }

    private func addNewTag() {
        let tag = String(newTag.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
        newTag = ""
        guard !tag.isEmpty, tags.count < Self.maxTags else { return }
        let known = choices.first { $0.caseInsensitiveCompare(tag) == .orderedSame } ?? tag
        if !tags.contains(known) { tags.append(known) }
    }

    private func write(_ words: String) async {
        saving = true
        defer { saving = false }
        let input = DayNoteSet.Input(day: day.text, text: words, tags: words.isEmpty ? nil : tags)
        let receipt = await journal.run(DayNoteSet.self, input)
        if receipt?.outcome == .applied { navigator.endFlow() }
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
                    KitField("Weight, \(unitWord)", text: $typed)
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

/// A workout by hand: type, start and minutes, then distance and effort (`WorkoutLog`), then what will be logged.
struct WorkoutFlow: View {
    enum Step: Hashable { case kind, when, distance, effort, confirm }

    /// Borg values behind the effort words.
    static let efforts: [(words: String, borg: Int64)] = [
        ("Easy", 9), ("Steady", 12), ("Hard", 15), ("Very hard", 17), ("Flat out", 19),
    ]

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
            }
        }
    }

    private var kindPage: some View {
        FlowPage("What did you do?", page: 0, of: 4, leave: leave) {
            VStack(spacing: ChoiceRow.gap) {
                ForEach(WorkoutLog.kinds, id: \.self) { k in
                    ChoiceRow(k == "other" ? "Other" : WorkoutLog.title(k)) {
                        kind = k
                        step = .when
                    }
                }
            }
        }
    }

    private var whenPage: some View {
        FlowPage(
            "How long?", page: 1, of: 4, back: { step = .kind }, leave: leave,
            primary: FlowAction("Next") { step = hasDistance ? .distance : .effort }
        ) {
            VStack(spacing: Space.xxxl) {
                AmountStepper(
                    value: $minutes, unit: "minutes", in: 5...600, step: 5, text: { journal.number($0) })
                DatePicker(
                    "Started", selection: Binding(get: { startTime }, set: { start = $0 }),
                    in: ...journal.clock(), displayedComponents: [.date, .hourAndMinute]
                )
                .font(look.font(TypeScale.body))
                .foregroundStyle(look.palette.muted.color)
                .tint(look.palette.accent.color)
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
