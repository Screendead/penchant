import Actions
import Engine
import Kit
import Store
import SwiftUI

/// A weight by hand, in the units from Settings (`WeightLog`), now or earlier; tape measures on an optional second page.
/// `weighInID` corrects one already logged, its date and its tape with it, or deletes it.
struct WeightFlow: View {
    enum Step: Hashable { case weight, tape }

    var weighInID: String?
    @State private var step: Step
    @State private var value: Double?
    /// The first weight ever, typed: there is no figure to start a line from.
    @State private var typed = ""
    /// Nil: now.
    @State private var at: Date?
    @State private var waist = ""
    @State private var neck = ""
    @State private var hips = ""
    @State private var saving = false
    /// What the page opened with, held from the tap that saves: the weigh-in it logs lands before it has slid away.
    @State private var held: Opened?
    /// The weigh-in being changed, as it was when the page opened.
    @State private var was: WeighIn?
    @Environment(AppModel.self) private var app
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.health) private var health
    /// Health's access for body mass when the page opened: the card stays only for someone not yet asked.
    @State private var healthAtOpen: HealthAccess?
    @State private var fromHealth: BodyMassReading?

    /// `start` opens on the tape page, for renders.
    init(weighInID: String? = nil, start: Step = .weight) {
        self.weighInID = weighInID
        _step = State(initialValue: start)
    }

    private struct Opened {
        var last: WeighIn?
        /// Health's body mass when it is newer than the last weigh-in.
        var health: BodyMassReading?
    }

    private var opened: Opened {
        if let held { return held }
        let last = journal.weighIns.map(\.weighIn).max { $0.atMs < $1.atMs }
        guard let fromHealth else { return Opened(last: last) }
        return Opened(last: last, health: fromHealth.at.timeIntervalSince1970 * 1000 > Double(last?.atMs ?? 0) ? fromHealth : nil)
    }

    private var units: MassUnits { app.settings?.units ?? .kilograms }
    private var perKg: Double { units == .pounds ? 1 / 0.45359237 : 1 }
    private var unitWord: String { units == .pounds ? "lb" : "kg" }
    private var range: ClosedRange<Double> { (20 * perKg).rounded(.up)...(400 * perKg).rounded(.down) }
    /// The weight being changed, else the newest, Health's or the journal's, in the person's units to one decimal; nil
    /// before the first, and while one is being typed.
    private var start: Double? {
        guard typed.isEmpty else { return nil }
        let kg = weighInID == nil ? opened.health?.kg ?? opened.last?.kg : was?.kg
        return kg.map { ($0 * perKg * 10).rounded() / 10 }
    }
    private var shown: Double? {
        if let start { return value ?? start }
        return number(typed).flatMap { range.contains($0) ? ($0 * 10).rounded() / 10 : nil }
    }
    private var saves: String {
        if weighInID != nil { return "Save" }
        return shown.map { "Log \(journal.number($0)) \(unitWord)" } ?? "Log"
    }

    var body: some View {
        FlowSteps(step) { step in
            switch step {
            case .weight: weightPage
            case .tape: tapePage
            }
        }
        .onAppear(perform: open)
    }

    /// Fills the pages from the weigh-in being changed.
    private func open() {
        guard was == nil, let weighInID, let old = journal.weighIns.first(where: { $0.id == weighInID })?.weighIn else { return }
        was = old
        at = Date(timeIntervalSince1970: Double(old.atMs) / 1000)
        func words(_ cm: Double?) -> String { cm.map { $0.formatted(.number.grouping(.never).precision(.fractionLength(0...1)).locale(journal.locale)) } ?? "" }
        waist = words(old.waistCm)
        neck = words(old.neckCm)
        hips = words(old.hipsCm)
    }

    private var weightPage: some View {
        FlowPage(
            weighInID == nil ? "What do you weigh?" : "Change weigh-in", page: 0, of: weighInID == nil ? 2 : 1,
            leave: FlowAction("Close") { navigator.endFlow() },
            primary: FlowAction(saves, enabled: shown != nil && !saving && tapeValid) { Task { await save() } },
            secondary: weighInID == nil
                ? FlowAction("Add waist, neck and hips") { step = .tape }
                : FlowAction("Delete weigh-in", enabled: !saving, ink: .danger) { Task { await delete() } }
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
                HStack(spacing: Space.s) {
                    DayPill(label: "The day you weighed yourself", day: journal.day(of: when), through: journal.today)
                    TimePill(label: "The time you weighed yourself", minutes: journal.minutes(of: when))
                }
                if weighInID != nil {
                    RowCard { LinkRow("Waist, neck and hips", value: tapeWords) { step = .tape } }
                } else if let reading = opened.health {
                    Text("Apple Health: \(journal.weightWords(kg: reading.kg, units: units)), \(dayWords(reading.at))")
                        .type(TypeScale.body, .muted).multilineTextAlignment(.center)
                } else if let last = opened.last {
                    Text("Last: \(journal.weightWords(kg: last.kg, units: units)), \(dayWords(Date(timeIntervalSince1970: Double(last.atMs) / 1000)))")
                        .type(TypeScale.body, .muted).multilineTextAlignment(.center)
                }
                if weighInID == nil, healthAtOpen == .notAsked {
                    HealthConnectCard(topic: .body) { Task { await readHealth() } }
                }
            }
            .frame(maxWidth: .infinity)
        }
        .task {
            guard weighInID == nil else { return }
            let files = journal.healthFiles
            healthAtOpen = await health.access(.body, in: files)
            await readHealth()
            await health.refresh(files)
        }
    }

    private var when: Binding<Date> { Binding(get: { at ?? journal.clock() }, set: { at = min($0, journal.clock()) }) }

    private func readHealth() async {
        let reading = await health.latestBodyMass(in: journal.healthFiles)
        // The figure arriving is not a change the person made, so it does not roll.
        var quiet = Transaction()
        quiet.disablesAnimations = true
        withTransaction(quiet) { fromHealth = reading }
    }

    // MARK: The tape

    /// Where a tape goes and the centimetres it may read, by the sex the estimate is worked out for.
    private struct Site: Identifiable {
        let id: String
        let label: String
        let cm: ClosedRange<Double>
        let text: Binding<String>
    }

    private var sites: [Site] {
        let sex = NavySex.of(journal.appState.intake)
        let waistAt = sex == .female ? "Waist at its narrowest" : "Waist at the navel"
        return [
            Site(id: "waist", label: waistAt, cm: 40...250, text: $waist),
            Site(id: "neck", label: "Neck, just below the voice box", cm: 20...80, text: $neck),
        ] + (sex == .male && was?.hipsCm == nil ? [] : [Site(id: "hips", label: "Hips at their widest", cm: 50...250, text: $hips)])
    }

    private var tapePage: some View {
        FlowPage(
            "Waist, neck and hips", page: 1, of: weighInID == nil ? 2 : 1, back: { step = .weight },
            leave: FlowAction("Close") { navigator.endFlow() },
            primary: FlowAction(saves, enabled: shown != nil && !saving && tapeValid) { Task { await save() } }
        ) {
            VStack(alignment: .leading, spacing: Space.l) {
                ForEach(sites) { site in
                    VStack(alignment: .leading, spacing: Space.s) {
                        Text("\(site.label), cm").type(TypeScale.body, .muted)
                        KitField("Not measured", text: site.text)
                            #if os(iOS)
                                .keyboardType(.decimalPad)
                            #endif
                        if !valid(site) {
                            Text("From \(Int(site.cm.lowerBound)) to \(Int(site.cm.upperBound)) cm.").type(TypeScale.bodyS, .danger)
                        }
                    }
                }
            }
        }
    }

    private func blank(_ text: String) -> Bool { text.trimmingCharacters(in: .whitespaces).isEmpty }

    private func number(_ text: String) -> Double? {
        Double(text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "."))
    }

    /// Blank is "not measured".
    private func valid(_ site: Site) -> Bool {
        blank(site.text.wrappedValue) || number(site.text.wrappedValue).map { site.cm.contains(($0 * 10).rounded() / 10) } == true
    }

    private var tapeValid: Bool { sites.allSatisfy(valid) }

    private var tapeWords: String {
        let given = [waist, neck, hips].filter { !blank($0) }
        return given.isEmpty ? "Not measured" : "\(given.joined(separator: ", ")) cm"
    }

    private func dayWords(_ at: Date) -> String {
        let day = journal.days.day(containing: at)
        if day == journal.today { return "today" }
        if day == journal.today.adding(days: -1) { return "yesterday" }
        return journal.dayWords(day)
    }

    // MARK: Saving

    private func save() async {
        guard let shown else { return }
        held = opened
        saving = true
        defer { saving = false }
        let receipt: ActionReceipt?
        if let weighInID {
            // A weight left as it was keeps the figure stored, whatever units it is read in.
            receipt = await journal.run(
                WeightFix.self,
                .init(
                    weighInId: weighInID, value: value == nil || value == start ? nil : shown, unit: units, waistCm: number(waist),
                    neckCm: number(neck), hipsCm: number(hips), at: at ?? journal.clock()))
        } else {
            receipt = await journal.run(
                WeightLog.self,
                .init(value: shown, unit: units, waistCm: number(waist), neckCm: number(neck), hipsCm: number(hips), at: at))
        }
        if receipt?.outcome == .applied { navigator.endFlow() } else { held = nil }
    }

    private func delete() async {
        guard let weighInID else { return }
        held = opened
        saving = true
        defer { saving = false }
        if await journal.run(WeightDelete.self, .init(weighInId: weighInID), confirmed: true)?.outcome == .applied {
            navigator.endFlow()
        } else {
            held = nil
        }
    }
}
