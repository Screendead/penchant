import Actions
import Kit
import PhotosUI
import Store
import SwiftUI

/// What the label page hands back: the figures read, and the serving the person settled on.
struct LabelResult: Equatable {
    var fields: LabelFields
    /// Alcohol only: one serving in ml, which the units are counted against.
    var servingMl: Double?

    /// The strength to store on a habit, or nil when the label gave too little for one.
    var strength: StrengthInput? {
        if let abv = fields.abv, let servingMl { return StrengthInput(unit: "ukUnit", servingMl: servingMl, abv: abv) }
        if fields.abv == nil, let mg = fields.caffeineMg { return StrengthInput(unit: "mg", caffeineMg: mg) }
        return nil
    }

    /// What an entry stores of its own: the ABV, or caffeine when the label gives no ABV.
    var entryStrength: (abv: Double?, caffeineMg: Double?)? {
        if let abv = fields.abv { return (abv, nil) }
        if let mg = fields.caffeineMg { return (nil, mg) }
        return nil
    }

    /// UK units in one serving: ml times ABV over 1000.
    var units: Double? { fields.abv.flatMap { abv in servingMl.map { $0 * abv / 1000 } } }
}

/// The label reader, one flow: the camera, then what was read on one page, then done. As a flow of its own
/// (`FlowRoute.label`, from the Log chooser) it goes on to pick or make the habit and log. Inside another flow (the
/// habit form's strength line, the amount flow's More) the caller shows it as one of its pages and gets the result
/// from `done`; `back` returns to the caller's page.
struct LabelFlow: View {
    enum Step: Hashable { case camera, result, pick, name }

    let target: LabelTarget
    var back: (() -> Void)?
    var done: ((LabelResult) -> Void)?

    @State private var step: Step
    @State private var fields: LabelFields?
    @State private var servingMl: Double?
    @State private var reading = false
    @State private var saving = false
    @State private var photo: PhotosPickerItem?
    @State private var picking = false
    @State private var newName = ""
    @State private var camera = LabelCamera()
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(AppModel.self) private var app
    @Environment(\.labelReader) private var reader
    @Environment(\.look) private var look

    /// `start` and `fields` open on the result page, for renders.
    init(
        target: LabelTarget, back: (() -> Void)? = nil, done: ((LabelResult) -> Void)? = nil, start: Step = .camera,
        fields: LabelFields? = nil
    ) {
        self.target = target
        self.back = back
        self.done = done
        _step = State(initialValue: start)
        _fields = State(initialValue: fields)
    }

    var body: some View {
        ZStack {
            switch step {
            case .camera: cameraPage.transition(look.transition(.move(edge: .leading)))
            case .result: resultPage.transition(look.transition(.move(edge: .trailing)))
            case .pick: pickPage.transition(look.transition(.move(edge: .trailing)))
            case .name: namePage.transition(look.transition(.move(edge: .trailing)))
            }
        }
        .animation(look.change(), value: step)
        .onAppear {
            if servingMl == nil { servingMl = defaultServing }
            if step == .camera { camera.start() }
        }
        .onDisappear { camera.stop() }
        .photosPicker(isPresented: $picking, selection: $photo, matching: .images)
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) { await read(data) }
                photo = nil
            }
        }
    }

    private func exit() { if let back { back() } else { navigator.endFlow() } }

    // MARK: Camera

    private var pages: Int { target.isLog && matched == nil && fields?.isEmpty == false ? 3 : 2 }

    private var cameraPage: some View {
        FlowPage("", eyebrow: "Read a label", page: 0, of: pages, leave: FlowAction("Close") { exit() }) {
            VStack(spacing: Space.xl) {
                finder
                // With no camera (the Simulator, or access refused) the shutter picks a photo instead.
                Shutter(enabled: !reading) {
                    if camera.usable {
                        Task { if let data = await camera.capture() { await read(data) } }
                    } else {
                        picking = true
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var finder: some View {
        RoundedRectangle(cornerRadius: 28, style: .continuous)
            .fill(Color(red: 0.086, green: 0.075, blue: 0.059))
            .overlay {
                if camera.usable { CameraPreview(session: camera.session).clipShape(RoundedRectangle(cornerRadius: 28)) }
            }
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(.white.opacity(0.5), lineWidth: 1.5)
                    .padding(26)
            }
            .overlay {
                if reading {
                    Text("Reading").type(TypeScale.body).foregroundStyle(.white)
                } else if camera.denied {
                    Text("The camera is off for Penchant in Settings.").type(TypeScale.body)
                        .foregroundStyle(.white).multilineTextAlignment(.center).padding(Space.xxl)
                }
            }
            .aspectRatio(0.7, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .accessibilityElement()
            .accessibilityLabel(camera.usable ? "Camera" : "No camera")
    }

    private func read(_ data: Data) async {
        reading = true
        let got = await reader.read(image: data)
        reading = false
        fields = got
        servingMl = defaultServing
        camera.stop()
        step = .result
    }

    private func readAgain() {
        fields = nil
        step = .camera
        camera.start()
    }

    // MARK: Result

    private var result: LabelResult { LabelResult(fields: fields ?? LabelFields(), servingMl: servingMl) }

    @ViewBuilder private var resultPage: some View {
        if let fields, target.isFood, !fields.per100.isEmpty || !fields.perServing.isEmpty {
            FlowPage(
                fields.name ?? "A food", eyebrow: "Label", page: 1, of: pages, back: { readAgain() },
                leave: FlowAction("Close") { exit() }, primary: primary,
                secondary: FlowAction("Read it again") { readAgain() }
            ) {
                NutritionPanel(fields: fields)
            }
        } else if target.isFood {
            FlowPage(
                "No figures on that label", eyebrow: "Label", page: 1, of: pages, back: { readAgain() },
                leave: FlowAction("Close") { exit() }, primary: FlowAction("Read it again") { readAgain() })
        } else if let fields, !fields.isEmpty {
            FlowPage(
                fields.name ?? unnamed, eyebrow: "Label", page: 1, of: pages, back: { readAgain() },
                leave: FlowAction("Close") { exit() }, primary: primary,
                secondary: FlowAction("Read it again") { readAgain() }
            ) {
                ChipWrap {
                    ForEach(chips, id: \.self) { Chip($0) }
                    if fields.abv != nil { servingChip }
                    if let units = result.units { Chip("\(oneDecimal(units)) units \(servingPhrase)") }
                }
            }
        } else {
            FlowPage(
                "No strength on that label", eyebrow: "Label", page: 1, of: pages, back: { readAgain() },
                leave: FlowAction("Close") { exit() }, primary: FlowAction("Read it again") { readAgain() })
        }
    }

    /// The title when the label carries no name.
    private var unnamed: String {
        if fields?.abv != nil { return "A drink" }
        if fields?.caffeineMg != nil { return "Caffeine" }
        return "Nicotine"
    }

    private var chips: [String] {
        guard let fields else { return [] }
        var out: [String] = []
        if let abv = fields.abv { out.append("\(journal.number(abv))%") }
        if let ml = fields.volumeMl { out.append(ml >= 700 ? "\(journal.number(ml)) ml bottle" : "\(journal.number(ml)) ml") }
        if let mg = fields.caffeineMg { out.append("\(journal.number(mg)) mg caffeine") }
        if let mg = fields.nicotineMg { out.append("\(journal.number(mg)) mg nicotine") }
        return out
    }

    /// The serving the units count against: tap to change it. An entry stores no serving, so on the amount page it
    /// is the habit's own, shown only when the habit has one.
    @ViewBuilder private var servingChip: some View {
        if target.isAmount {
            if let ml = servingMl { Chip(["\(journal.number(ml)) ml", servingWord(ml)].compactMap { $0 }.joined(separator: " ")) }
        } else {
            servingMenu
        }
    }

    private var servingMenu: some View {
        Menu {
            ForEach(servingChoices, id: \.self) { ml in
                Button("\(journal.number(ml)) ml \(servingWord(ml) ?? "")") { servingMl = ml }
            }
        } label: {
            Chip(servingMl.map { ml in ["\(journal.number(ml)) ml", servingWord(ml)].compactMap { $0 }.joined(separator: " ") } ?? "Size?")
        }
        .buttonStyle(.plain)
        .accessibilityHint("Change the serving")
    }

    private var servingChoices: [Double] {
        let abv = fields?.abv ?? 0
        var out: [Double] = abv >= 20 ? [25, 35, 50] : abv >= 8 ? [125, 175, 250] : [330, 440, 500, 568]
        if let ml = fields?.volumeMl, ml <= 1000, !out.contains(ml) { out.append(ml) }
        return out.sorted()
    }

    /// "glass", "measure", or nil when the serving is the whole container.
    private func servingWord(_ ml: Double) -> String? {
        if ml == fields?.volumeMl { return nil }
        let abv = fields?.abv ?? 0
        return abv >= 20 ? "measure" : abv >= 8 ? "glass" : nil
    }

    private var servingPhrase: String { servingMl.flatMap(servingWord).map { "a \($0)" } ?? "each" }

    /// The habit's own serving, else a glass of wine or a measure of a spirit, else the container. Shown as a chip
    /// the person can change, never stored without them seeing it.
    private var defaultServing: Double? {
        if let ml = targetHabit?.strength?.servingMl { return ml }
        if target.isAmount { return nil }
        guard let abv = fields?.abv else { return nil }
        if abv >= 20 { return 25 }
        if abv >= 8, (fields?.volumeMl ?? 1000) > 500 { return 175 }
        return fields?.volumeMl
    }

    private func oneDecimal(_ x: Double) -> String { journal.number((x * 10).rounded() / 10) }

    private var primary: FlowAction {
        let ready = !saving && result.strength != nil
        switch target {
        case .log:
            if let habit = matched {
                return FlowAction("Log \(journal.amountWords(1, of: habit))", enabled: !saving) {
                    Task { await log(habit) }
                }
            }
            return FlowAction("Next", enabled: !saving) { step = .pick }
        case .habitStrength:
            return FlowAction("Save", enabled: ready) { done?(result) }
        case .meal, .food:
            let read = fields.map { !$0.per100.isEmpty || !$0.perServing.isEmpty } ?? false
            return FlowAction("Save", enabled: read && !saving) { done?(result) }
        case .amount:
            let figure: String? =
                if let abv = fields?.abv { "\(journal.number(abv))%" } else {
                    fields?.caffeineMg.map { "\(journal.number($0)) mg caffeine" }
                }
            return FlowAction("Use \(figure ?? "it")", enabled: figure != nil) { done?(result) }
        }
    }

    // MARK: Which habit

    private var targetHabit: Habit? {
        switch target {
        case .log: matched
        case .habitStrength(let id): id.flatMap { journal.habit($0) }
        case .meal, .food: nil
        case .amount(let id, _): journal.habit(id)
        }
    }

    private var alcohol: Bool { fields?.abv != nil }

    /// The one habit this label is for: the only one with this kind of strength, else the only one whose name says
    /// it. Nil when none or several, so the person picks.
    private var matched: Habit? {
        guard let fields, !fields.isEmpty else { return nil }
        let habits = journal.activeHabits
        let byStrength = habits.filter { h in h.strength.map { ($0.unit != .mg) == alcohol } ?? false }
        if byStrength.count == 1 { return byStrength[0] }
        if byStrength.count > 1 { return nil }
        guard alcohol || fields.caffeineMg != nil else { return nil }
        let words = alcohol ? Self.drinkWords : Self.caffeineWords
        let byName = habits.filter { h in words.contains { h.name.lowercased().contains($0) } }
        return byName.count == 1 ? byName[0] : nil
    }

    private static let drinkWords = [
        "wine", "beer", "cider", "lager", "ale", "gin", "vodka", "whisk", "rum", "prosecco", "champagne", "spirit",
        "drink", "alcohol", "booze",
    ]
    private static let caffeineWords = ["coffee", "tea", "caffeine", "energy", "cola", "espresso"]

    private var pickPage: some View {
        FlowPage(
            "Which habit?", eyebrow: "Label", page: 2, of: 3, back: { step = .result }, leave: FlowAction("Close") { exit() }
        ) {
            VStack(alignment: .leading, spacing: ChoiceRow.gap) {
                ForEach(journal.activeHabits, id: \.id) { habit in
                    ChoiceRow(habit.name) { Task { await log(habit) } }.disabled(saving)
                }
                ChoiceRow("A new habit") {
                    newName = fields?.name ?? ""
                    step = .name
                }
            }
        }
    }

    private var namePage: some View {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        return FlowPage(
            "What's it called?", eyebrow: "Label", page: 2, of: 3, back: { step = .pick }, leave: FlowAction("Close") { exit() },
            primary: FlowAction(trimmed.isEmpty ? "Add" : "Add \(trimmed)", enabled: !trimmed.isEmpty && !saving) {
                Task { await create(trimmed) }
            }
        ) {
            KitField("Wine, beer, coffee", text: $newName).submitLabel(.done)
        }
    }

    // MARK: Writes

    private var day: DayKey {
        if case .log(let day) = target { return day }
        return journal.day
    }

    /// Gives a habit with no strength the one read, then logs one of it.
    private func log(_ habit: Habit) async {
        saving = true
        defer { saving = false }
        if habit.strength == nil, let strength = result.strength {
            var input = HabitEdit.Input(habitId: habit.id)
            input.strength = .set(strength)
            guard await journal.run(HabitEdit.self, input, confirmed: true)?.outcome == .applied else { return }
        }
        let own = result.entryStrength
        let receipt = await journal.run(
            EntryLog.self,
            .init(
                habitId: habit.id, quantity: 1, at: journal.defaultTime(on: day), abv: own?.abv,
                caffeineMg: own?.caffeineMg),
            confirmed: true)
        guard receipt?.outcome == .applied else { return }
        journal.flashRow(habit.id)
        let entryID = receipt?.refs.first { $0.collection == .activities }?.id
        if let entryID, (app.settings?.moodPrompts ?? .never).asks {
            navigator.start(.mood(entryID: entryID))
        } else {
            navigator.endFlow()
        }
    }

    private func create(_ name: String) async {
        saving = true
        let word = servingMl.flatMap(servingWord)
        let input = HabitCreate.Input(
            name: name, unit: word == nil ? "drink" : "item", unitLabel: word.map { $0 == "glass" ? "glasses" : "\($0)s" },
            unitSingular: word, strength: result.strength)
        let receipt = await journal.run(HabitCreate.self, input, confirmed: true)
        saving = false
        guard receipt?.outcome == .applied, let id = receipt?.refs.first(where: { $0.collection == .vices })?.id,
            let habit = journal.habit(id)
        else { return }
        await log(habit)
    }
}

extension LabelTarget {
    fileprivate var isLog: Bool { if case .log = self { true } else { false } }
    fileprivate var isAmount: Bool { if case .amount = self { true } else { false } }
    fileprivate var isFood: Bool {
        switch self {
        case .meal, .food: true
        default: false
        }
    }
}

/// The capture button: a ring around a disc, in ink.
private struct Shutter: View {
    let enabled: Bool
    let action: () -> Void
    @Environment(\.look) private var look

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(look.palette.text.color)
                .padding(8)
                .overlay(Circle().strokeBorder(look.palette.text.color, lineWidth: 4))
                .frame(width: 76, height: 76)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .accessibilityLabel("Read the label")
    }
}

/// Chips left to right, wrapping onto new lines.
private struct ChipWrap: Layout {
    var gap: CGFloat = 10

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews)
        return CGSize(width: proposal.width ?? rows.width, height: rows.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = arrange(width: bounds.width, subviews)
        for (i, p) in rows.points.enumerated() {
            subviews[i].place(
                at: CGPoint(x: bounds.minX + p.x, y: bounds.minY + p.y), proposal: .init(width: bounds.width, height: nil))
        }
    }

    private func arrange(width: CGFloat, _ subviews: Subviews) -> (points: [CGPoint], width: CGFloat, height: CGFloat) {
        var points: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            var size = view.sizeThatFits(.init(width: width, height: nil))
            size.width = min(size.width, width)
            if x > 0, x + size.width > width {
                x = 0
                y += line + gap
                line = 0
            }
            points.append(CGPoint(x: x, y: y))
            x += size.width + gap
            line = max(line, size.height)
            widest = max(widest, x - gap)
        }
        return (points, widest, y + line)
    }
}

/// A nutrition panel as read: per 100 g or ml and per serving, each figure only where the reader got one.
private struct NutritionPanel: View {
    let fields: LabelFields
    @Environment(JournalModel.self) private var journal

    static let rows: [(Nutrient, String, String)] = [
        (.kcal, "Energy", "kcal"), (.fatG, "Fat", "g"), (.satFatG, "Saturates", "g"), (.carbG, "Carbohydrate", "g"),
        (.sugarG, "Sugars", "g"), (.fibreG, "Fibre", "g"), (.proteinG, "Protein", "g"), (.saltG, "Salt", "g"),
    ]

    @Environment(\.dynamicTypeSize) private var size

    private var servingWords: String { fields.servingAmount.map { "\(journal.number($0)) g" } ?? "Serving" }

    var body: some View {
        if size.isAccessibilitySize { stacked } else { grid }
    }

    /// At the largest sizes three columns break words, so each nutrient takes its own lines.
    private var stacked: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            ForEach(Self.rows, id: \.0) { n, name, unit in
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text(name).type(TypeScale.body, .text)
                    Text("100 g: " + (fields.per100[n.rawValue].map { "\(journal.number($0)) \(unit)" } ?? "–"))
                        .type(TypeScale.body, .muted)
                    Text("\(servingWords): " + (fields.perServing[n.rawValue].map { "\(journal.number($0)) \(unit)" } ?? "–"))
                        .type(TypeScale.body, .muted)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var grid: some View {
        Grid(alignment: .leading, horizontalSpacing: Space.l, verticalSpacing: Space.m) {
            GridRow {
                Text("")
                Text("100 g").type(TypeScale.label, .muted).gridColumnAlignment(.trailing)
                Text(servingWords).type(TypeScale.label, .muted)
                    .gridColumnAlignment(.trailing)
            }
            ForEach(Self.rows, id: \.0) { n, name, unit in
                GridRow {
                    Text(name).type(TypeScale.body, .text)
                    cell(fields.per100[n.rawValue], unit)
                    cell(fields.perServing[n.rawValue], unit)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func cell(_ v: Double?, _ unit: String) -> some View {
        Text(v.map { "\(journal.number($0)) \(unit)" } ?? "–").type(TypeScale.body, v == nil ? .muted : .text)
            .monospacedDigit()
    }
}
