import Actions
import Engine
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

    /// How many of the habit's own servings `count` of this drink are, so the journal, which counts the habit's
    /// serving, holds the millilitres and units the page showed: one 250 ml glass is 250/175 of a 175 ml habit's. The
    /// count itself where either serving is unknown.
    func quantity(_ count: Double, of strength: HabitStrength?) -> Double {
        guard fields.abv != nil, let strength, strength.unit != .mg, let own = strength.servingMl, own > 0,
            let servingMl, servingMl > 0
        else { return count }
        return count * servingMl / own
    }
}

/// The label reader: the camera, which moves on by itself once it has read the label, then one page with what was
/// read and one button. As a flow of its own (`FlowRoute.label`) what it read decides where it goes: a nutrition
/// panel to the meal's check page, a strength to the drink. Inside another flow (the habit's strength, an entry's, a
/// meal, a saved food) the caller shows it as one of its pages and gets the result from `done`; `back` returns to the
/// caller's page.
struct LabelFlow: View {
    enum Step: Hashable { case camera, result, meal, name }

    let target: LabelTarget
    var back: (() -> Void)?
    var done: ((LabelResult) -> Void)?

    @State private var step: Step
    @State private var fields: LabelFields?
    @State private var servingMl: Double?
    @State private var count: Double = 1
    /// The habit picked here; nil leaves the one the label is certainly for, if any.
    @State private var picked: String?
    @State private var reading = false
    /// The photo being read, shown in the camera's place meanwhile.
    @State private var still: UIImage?
    @State private var saving = false
    @State private var photo: PhotosPickerItem?
    @State private var picking = false
    @State private var newName = ""
    @State private var camera = LabelCamera()
    /// The photo last read here, for the coach to read when this phone could not; dropped with the page.
    @State private var unread: CoachPhoto?
    @State private var asking = false
    @State private var trouble: String?
    @Environment(CoachCenter.self) private var coach: CoachCenter?
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(AppModel.self) private var app
    @Environment(\.labelReader) private var reader
    @Environment(\.look) private var look

    /// `start` and `fields` open on a later page, for renders.
    init(
        target: LabelTarget, back: (() -> Void)? = nil, done: ((LabelResult) -> Void)? = nil, start: Step = .camera,
        fields: LabelFields? = nil, unread: CoachPhoto? = nil
    ) {
        self.target = target
        self.back = back
        self.done = done
        _step = State(initialValue: start)
        _fields = State(initialValue: fields)
        _unread = State(initialValue: unread)
    }

    var body: some View {
        FlowSteps(step) { step in
            switch step {
            case .camera: cameraPage
            case .result: resultPage
            case .meal: MealFlow(day: day, label: result, back: readAgain)
            case .name: namePage
            }
        }
        .onAppear {
            if servingMl == nil { servingMl = defaultServing }
            if step == .camera { camera.start(steady: took) }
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
    private var leave: FlowAction { FlowAction("Close") { navigator.endFlow() } }

    // MARK: Camera

    private var cameraPage: some View {
        FlowPage("Read a label", back: back, leave: leave) {
            VStack(spacing: Space.xl) {
                finder
                if camera.usable {
                    Shutter(enabled: !reading) { Task { if let data = await camera.capture() { await read(data) } } }
                } else {
                    // The Simulator, or access refused.
                    PrimaryButton("Choose a photo", enabled: !reading) { picking = true }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var finder: some View {
        let shape = RoundedRectangle(cornerRadius: look.corner(Radius.card), style: .continuous)
        return shape
            .fill(.black)
            .overlay {
                if let still {
                    Image(uiImage: still).resizable().scaledToFill()
                } else if camera.usable {
                    CameraPreview(session: camera.session)
                }
            }
            .clipShape(shape)
            .overlay {
                RoundedRectangle(cornerRadius: look.corner(Radius.tile), style: .continuous)
                    .strokeBorder(.white.opacity(0.5), lineWidth: 1.5)
                    .padding(Space.xl)
            }
            .overlay {
                if reading {
                    Text("Reading").foregroundStyle(.white).type(TypeScale.body)
                        .padding(.horizontal, Space.l).padding(.vertical, Space.s)
                        .background(.black.opacity(0.7), in: Capsule())
                } else if camera.denied {
                    Text("The camera is off for Penchant in Settings.").foregroundStyle(.white).type(TypeScale.body)
                        .multilineTextAlignment(.center).padding(Space.xxxl)
                }
            }
            .aspectRatio(0.8, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .accessibilityElement()
            .accessibilityLabel(camera.usable ? "Camera" : "No camera")
    }

    private func read(_ data: Data) async {
        reading = true
        still = UIImage(data: data)
        let got = await reader.read(image: data)
        unread = CoachPhoto(data)
        still = nil
        reading = false
        took(got)
    }

    /// Goes where the figures belong.
    private func took(_ got: LabelFields) {
        camera.stop()
        fields = got
        servingMl = defaultServing
        count = 1
        picked = nil
        let panel = !got.per100.isEmpty || !got.perServing.isEmpty
        switch target {
        case .meal, .food:
            if panel, let done { done(result) } else { step = .result }
        case .log:
            let drink = got.abv != nil || got.nicotineMg != nil || (got.caffeineMg != nil && !candidates.isEmpty)
            step = panel && !drink ? .meal : .result
        case .habitStrength, .amount: step = .result
        }
    }

    /// Sends the photo on this tap; its figures land where the phone's own would have.
    private func askCoach() {
        guard let unread, let coach, let settings = app.settings else { return }
        asking = true
        trouble = nil
        Task {
            let context = PhoneTierContext(journal: journal, settings: settings, navigator: navigator)
            let read = await CoachLabel.read(unread, coach: coach, context: context)
            asking = false
            switch read {
            case .success(let fields): took(fields)
            case .failure(let failure): trouble = CoachLabel.words(failure)
            }
        }
    }

    private func readAgain() {
        fields = nil
        unread = nil
        trouble = nil
        step = .camera
        camera.start(steady: took)
    }

    // MARK: Result

    private var result: LabelResult { LabelResult(fields: fields ?? LabelFields(), servingMl: servingMl) }
    private var hasStrength: Bool { fields.map { $0.abv != nil || $0.caffeineMg != nil || $0.nicotineMg != nil } ?? false }

    @ViewBuilder private var resultPage: some View {
        if let fields, !target.isFood, hasStrength {
            FlowPage(
                fields.name ?? unnamed, eyebrow: "Label", back: { readAgain() }, leave: leave, primary: primary,
                secondary: target.isLog && !(fields.per100.isEmpty && fields.perServing.isEmpty)
                    ? FlowAction("Log it as food") { step = .meal } : nil
            ) {
                VStack(alignment: .leading, spacing: Space.xxl) {
                    figures
                    if fields.abv != nil, !target.isAmount { servings }
                    if target.isLog {
                        habitChoice
                        AmountStepper(
                            value: $count, unit: countWord, in: 0.25...20, step: 0.5, text: { journal.number($0) })
                    }
                }
            }
        } else {
            FlowPage(
                target.isFood ? "No figures on that label" : "Nothing to log on that label", back: { readAgain() }, leave: leave,
                primary: FlowAction("Read it again", enabled: !asking) { readAgain() },
                secondary: unread != nil && coach != nil ? FlowAction("Ask the coach to read it", enabled: !asking) { askCoach() } : nil
            ) {
                if let unread {
                    VStack(alignment: .leading, spacing: Space.l) {
                        PhotoThumb(photo: unread, side: 260, whole: true).frame(maxWidth: .infinity)
                        if asking {
                            LensWorking(word: "Reading")
                        } else {
                            Text(trouble ?? "Asking sends this photo to Claude.").type(TypeScale.body, trouble == nil ? .muted : .text)
                        }
                    }
                }
            }
        }
    }

    /// The title when the label carries no name.
    private var unnamed: String {
        fields?.abv != nil ? "A drink" : fields?.caffeineMg != nil ? "Caffeine" : "Nicotine"
    }

    /// What was read, large, and for a drink what the amount chosen comes to.
    private var figures: some View {
        AdaptiveRow(spacing: Space.xxl) {
            if let abv = fields?.abv {
                figure("\(journal.number(abv))%", "alcohol")
                if !target.isAmount, let units = result.units {
                    let all = ((target.isLog ? count : 1) * units * 10).rounded() / 10
                    figure(journal.number(all), all == 1 ? "unit" : "units")
                }
            } else if let mg = fields?.caffeineMg {
                figure(journal.number((target.isLog ? count : 1) * mg), "mg caffeine")
            }
            if let mg = fields?.nicotineMg { figure(journal.number(mg), "mg nicotine") }
        }
    }

    private func figure(_ value: String, _ words: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).type(TypeScale.monoXL).fontWeight(.bold).contentTransition(.numericText())
            Text(words).type(TypeScale.body, .muted)
        }
        .accessibilityElement(children: .combine)
        .changes(on: value)
    }

    /// The size of one: the units count against it.
    private var servings: some View {
        WordFlow(spacing: Space.xs) {
            ForEach(servingChoices, id: \.self) { ml in
                WordChip(
                    ["\(journal.number(ml)) ml", ml >= 700 && ml == fields?.volumeMl ? "bottle" : nil].compactMap { $0 }.joined(separator: " "),
                    selected: servingMl == ml
                ) { servingMl = ml }
            }
        }
        .changes(on: servingMl)
    }

    private var servingChoices: [Double] {
        let abv = fields?.abv ?? 0
        var out: [Double] = abv >= 20 ? [25, 35, 50] : abv >= 8 ? [125, 175, 250] : [330, 440, 500, 568]
        for ml in [fields?.volumeMl, defaultServing].compactMap({ $0 }) where ml <= 1000 && !out.contains(ml) { out.append(ml) }
        return out.sorted()
    }

    /// "glass", "measure", or nil when the serving is the whole container.
    private var servingWord: String? {
        guard let abv = fields?.abv, servingMl != fields?.volumeMl else { return nil }
        return abv >= 20 ? "measure" : abv >= 8 ? "glass" : nil
    }

    private var countWord: String {
        guard let word = servingWord else {
            if let habit, fields?.abv == nil { return journal.unitWord(count, of: habit) }
            return fields?.abv == nil ? "" : count == 1 ? "drink" : "drinks"
        }
        return count == 1 ? word : word == "glass" ? "glasses" : "\(word)s"
    }

    /// The habit's own serving, else a glass of wine or a measure of a spirit, else the container.
    private var defaultServing: Double? {
        if let ml = habit?.strength?.servingMl { return ml }
        if target.isAmount { return nil }
        guard let abv = fields?.abv else { return nil }
        if abv >= 20 { return 25 }
        if abv >= 8, (fields?.volumeMl ?? 1000) > 500 { return 175 }
        return fields?.volumeMl ?? 330
    }

    private var primary: FlowAction {
        switch target {
        case .log:
            return FlowAction(logWords, enabled: !saving && habit != nil) { if let habit { Task { await log(habit) } } }
        case .habitStrength:
            return FlowAction("Save", enabled: !saving && result.strength != nil) { done?(result) }
        case .meal, .food:
            return FlowAction("Read it again") { readAgain() }
        case .amount:
            let figure = fields?.abv.map { "\(journal.number($0))%" } ?? fields?.caffeineMg.map { "\(journal.number($0)) mg caffeine" }
            return FlowAction("Use \(figure ?? "it")", enabled: figure != nil) { done?(result) }
        }
    }

    /// "Log 1 glass" while the glass is the habit's own; "Log 250 ml" when it is another size, which is not one of
    /// the habit's glasses.
    private var logWords: String {
        guard let habit else { return "Log it" }
        let quantity = result.quantity(count, of: habit.strength)
        if quantity == count { return "Log \(journal.amountWords(count, of: habit))" }
        return "Log \(journal.number((count * (servingMl ?? 0)).rounded())) ml"
    }

    // MARK: Which habit

    /// A line naming the habit when the label is certainly its; else the habits it could be, to pick from.
    @ViewBuilder private var habitChoice: some View {
        if let habit = matched, picked == nil {
            HStack(spacing: Space.s) {
                HabitDot(slot: journal.slot(of: habit.id))
                Text(habit.name).type(TypeScale.rowTitle)
            }
            .accessibilityElement(children: .combine)
        } else {
            WordFlow(spacing: Space.xs) {
                ForEach(candidates.isEmpty ? open : candidates, id: \.id) { habit in
                    WordChip(habit.name, selected: picked == habit.id) {
                        picked = habit.id
                        if let ml = habit.strength?.servingMl { servingMl = ml }
                    }
                }
                WordChip("+ New", selected: false, says: "A new habit") {
                    newName = fields?.name ?? ""
                    step = .name
                }
            }
            .changes(on: picked)
        }
    }

    private var habit: Habit? {
        switch target {
        case .log: picked.flatMap(journal.habit) ?? matched
        case .habitStrength(let id): id.flatMap(journal.habit)
        case .meal, .food: nil
        case .amount(let id, _): journal.habit(id)
        }
    }

    private var open: [Habit] { journal.activeHabits.filter { !$0.locked } }

    /// The one habit this label is for; nil when none or several, so the person picks.
    private var matched: Habit? { candidates.count == 1 ? candidates[0] : nil }

    /// The habits with this kind of strength or category, else those whose name says it.
    private var candidates: [Habit] {
        guard let fields else { return [] }
        let kind: HabitCategory, words: [String]
        if fields.abv != nil {
            (kind, words) = (.alcohol, Self.drinkWords)
        } else if fields.caffeineMg != nil {
            (kind, words) = (.caffeine, Self.caffeineWords)
        } else if fields.nicotineMg != nil {
            (kind, words) = (.nicotine, Self.nicotineWords)
        } else {
            return []
        }
        let known = open.filter { h in
            h.category == kind || (h.strength.map { kind == .alcohol ? $0.unit != .mg : kind == .caffeine && $0.unit == .mg } ?? false)
        }
        if !known.isEmpty { return known }
        // From the start of a word, so "cola" is not in Chocolate.
        return open.filter { h in
            h.name.lowercased().split { !$0.isLetter }.contains { part in words.contains { part.hasPrefix($0) } }
        }
    }

    private static let drinkWords = [
        "wine", "beer", "cider", "lager", "ale", "gin", "vodka", "whisk", "rum", "prosecco", "champagne", "spirit",
        "drink", "alcohol", "booze",
    ]
    private static let caffeineWords = ["coffee", "tea", "caffeine", "energy", "cola", "espresso"]
    private static let nicotineWords = ["vape", "vaping", "cig", "smok", "nicotine", "gum", "snus", "pouch", "patch", "tobacco"]

    private var namePage: some View {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        return FlowPage(
            "What's it called?", eyebrow: "Label", back: { step = .result }, leave: leave,
            primary: FlowAction(trimmed.isEmpty ? "Add" : "Add \(trimmed)", enabled: !trimmed.isEmpty && !saving) {
                Task { await create(trimmed) }
            }
        ) {
            KitField("Wine, beer, coffee", text: $newName).submitLabel(.done)
        }
    }

    // MARK: Writes

    private var day: DayKey {
        switch target {
        case .log(let day), .meal(let day), .amount(_, let day): day
        case .habitStrength, .food: journal.day
        }
    }

    /// Gives a habit with no strength the one read, then logs what the page shows.
    private func log(_ habit: Habit) async {
        saving = true
        defer { saving = false }
        let quantity = result.quantity(count, of: habit.strength)
        if habit.strength == nil, let strength = result.strength {
            var input = HabitEdit.Input(habitId: habit.id)
            input.strength = .set(strength)
            guard await journal.run(HabitEdit.self, input, confirmed: true)?.outcome == .applied else { return }
        }
        let own = result.entryStrength
        let receipt = await journal.run(
            EntryLog.self,
            .init(
                habitId: habit.id, quantity: quantity, at: journal.defaultTime(on: day), abv: own?.abv,
                caffeineMg: own?.caffeineMg),
            confirmed: true)
        guard let receipt, receipt.outcome == .applied else { return }
        journal.flashRow(habit.id)
        navigator.askMood(after: receipt, settings: app.settings)
    }

    private func create(_ name: String) async {
        saving = true
        let word = servingWord
        let category: HabitCategory? =
            fields?.abv != nil ? .alcohol : fields?.caffeineMg != nil ? .caffeine : fields?.nicotineMg != nil ? .nicotine : nil
        var input = HabitCreate.Input(
            name: name, unit: word == nil ? "drink" : "item", unitLabel: word.map { $0 == "glass" ? "glasses" : "\($0)s" },
            unitSingular: word, strength: result.strength)
        input.category = category?.rawValue
        let receipt = await journal.run(HabitCreate.self, input, confirmed: true)
        saving = false
        guard receipt?.outcome == .applied, let id = receipt?.refs.first(where: { $0.collection == .vices })?.id else { return }
        // The new habit reaches the journal through its listener.
        for _ in 0..<50 where journal.habit(id) == nil { try? await Task.sleep(for: .milliseconds(20)) }
        guard let habit = journal.habit(id) else { return }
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
