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

    /// The strength to store on a habit, a drink counted as `kept` counts one, or nil when the label gave too little.
    func strength(like kept: StrengthInput?) -> StrengthInput? {
        if let abv = fields.abv, let servingMl { return .drink(abv: abv, servingMl: servingMl, like: kept) }
        if fields.abv == nil, let mg = fields.caffeineMg { return StrengthInput(unit: "mg", caffeineMg: mg) }
        return nil
    }

    /// What an entry stores of its own: the ABV, or caffeine when the label gives no ABV.
    var entryStrength: (abv: Double?, caffeineMg: Double?)? {
        if let abv = fields.abv { return (abv, nil) }
        if let mg = fields.caffeineMg { return (nil, mg) }
        return nil
    }

    /// `count` of it as food, counted as the habit's: a can whole, a glass of a bottle. Nil without its name or its size, which
    /// leaves an entry with its strength alone.
    func item(_ count: Double, countedAs habitID: String, _ strength: HabitStrength?) -> MealItemInput? {
        guard let name = fields.name, !name.isEmpty else { return nil }
        let one: (ml: Double, nutrients: [String: Double])
        if fields.abv != nil, let servingMl {
            one = (servingMl, fields.nutrients(in: servingMl))
        } else if fields.abv == nil, let whole = fields.whole {
            one = whole
        } else {
            return nil
        }
        return MealItemInput(
            name: String(name.prefix(60)), amount: Nutrients.figure(one.ml * count), unit: "ml", est: false,
            nutrients: one.nutrients.mapValues { Nutrients.figure($0 * count) }, food: true,
            counts: [MealCountInput(habitId: habitID, quantity: quantity(count, of: strength))])
    }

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

/// The label reader: a photo, taken or chosen, which the coach's model reads, then one page with what was read and one
/// button. As a flow of its own (`FlowRoute.label`) what it read decides where it goes: a nutrition
/// panel to the meal's check page, a strength to the drink. Inside another flow (the habit's strength, an entry's, a
/// meal, a saved food) the caller shows it as one of its pages and gets the result from `done`; `back` returns to the
/// caller's page.
struct LabelFlow: View {
    enum Step: Hashable { case camera, result, meal, name }

    let target: LabelTarget
    /// The size already picked on the page this was opened from.
    let serving: Double?
    var back: (() -> Void)?
    var done: ((LabelResult) -> Void)?

    @State private var step: Step
    @State private var fields: LabelFields?
    /// The size given here, where the label's was not in the photo; `sizing` while it is not one of those offered.
    @State private var holds: Double?
    @State private var sizing = false
    /// The name typed, where none could be read.
    @State private var named = ""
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
    /// The photo nothing was read from, to send again or to the coach; dropped with the page. `trouble` says why it was not read.
    @State private var unread: CoachPhoto?
    @State private var trouble: String?
    @State private var asking: Task<Void, Never>?
    @Environment(CoachCenter.self) private var coach: CoachCenter?
    @Environment(ConversationModel.self) private var conversation: ConversationModel?
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(AppModel.self) private var app
    @Environment(\.look) private var look

    /// `start` and `fields` open on a later page, for renders.
    init(
        target: LabelTarget, serving: Double? = nil, back: (() -> Void)? = nil, done: ((LabelResult) -> Void)? = nil,
        start: Step = .camera, fields: LabelFields? = nil, unread: CoachPhoto? = nil
    ) {
        self.target = target
        self.serving = serving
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
            if step == .camera { camera.start() }
        }
        .onDisappear {
            asking?.cancel()
            camera.stop()
        }
        .photosPicker(isPresented: $picking, selection: $photo, matching: .images)
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) { read(data) }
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
                    Shutter(enabled: !reading) { Task { if let data = await camera.capture() { read(data) } } }
                    QuietButton("Choose a photo", ink: .text) { picking = true }.disabled(reading)
                } else {
                    // The Simulator, or access refused.
                    PrimaryButton("Choose a photo", enabled: !reading) { picking = true }
                }
                if coach?.consent.ticked(.food) == true { Text(CoachPhoto.words).type(TypeScale.bodyS, .muted) }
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

    private func read(_ data: Data) {
        still = UIImage(data: data)
        read { await CoachPhoto.made(from: data) }
    }

    private func read(_ load: @escaping () async -> CoachPhoto?) {
        asking?.cancel()
        reading = true
        asking = Task {
            let photo = await load()
            let (got, why) = await figures(photo)
            guard !Task.isCancelled else { return }
            (unread, trouble, still, reading) = (photo, why, nil, false)
            took(got)
        }
    }

    /// What the coach's model read, or why it could not be asked.
    private func figures(_ photo: CoachPhoto?) async -> (LabelFields, String?) {
        guard let photo else { return (LabelFields(), "That couldn't be read as a photo.") }
        guard let coach, let settings = app.settings else { return (LabelFields(), WorkingWords.failure(.other)) }
        let context = PhoneTierContext(journal: journal, settings: settings, navigator: navigator)
        return switch await CoachLabel.read(photo, coach: coach, context: context) {
        case .success(let got): (got, nil)
        case .failure(.reason(.unclear)): (LabelFields(), nil)
        case .failure(let failure): (LabelFields(), CoachLabel.words(failure))
        }
    }

    /// Goes where the figures belong.
    private func took(_ got: LabelFields) {
        camera.stop()
        fields = got
        (holds, sizing, named) = (nil, false, "")
        servingMl = defaultServing
        count = 1
        picked = nil
        let panel = !got.per100.isEmpty || !got.perServing.isEmpty
        switch target {
        case .meal, .food:
            if panel, let done { done(result) } else { step = .result }
        case .log:
            let drink = got.abv != nil || got.nicotineMg != nil || (got.hasCaffeine && !candidates.isEmpty)
            step = panel && !drink ? .meal : .result
        case .habitStrength, .amount: step = .result
        }
    }

    /// No label to log from: the photo waits in the conversation for the person's words.
    private func tellCoach(_ photo: CoachPhoto) {
        conversation?.attach([{ photo.jpeg }])
        navigator.endFlow()
        navigator.openCoach(.typing)
    }

    private func readAgain() {
        fields = nil
        unread = nil
        trouble = nil
        step = .camera
        camera.start()
    }

    // MARK: Result

    /// What was read, with the size and the name given here where the label showed neither.
    private var result: LabelResult {
        var read = (fields ?? LabelFields()).holding(holds)
        let typed = named.trimmingCharacters(in: .whitespacesAndNewlines)
        if read.name == nil, !typed.isEmpty { read.name = typed }
        return LabelResult(fields: read, servingMl: servingMl)
    }
    private var strength: StrengthInput? { result.strength(like: journal.drinkCount(for: habit?.id)) }
    private var hasStrength: Bool { fields.map { $0.abv != nil || $0.hasCaffeine || $0.nicotineMg != nil } ?? false }

    @ViewBuilder private var resultPage: some View {
        if let fields, !target.isFood, hasStrength {
            FlowPage(fields.name ?? unnamed, eyebrow: "Label", back: { readAgain() }, leave: leave, primary: primary) {
                VStack(alignment: .leading, spacing: Space.xxl) {
                    figures
                    if fields.unsized { size }
                    if fields.abv != nil, !target.isAmount { servings }
                    if target.isLog {
                        if fields.name == nil { KitField("What is it called?", text: $named) }
                        habitChoice
                        AmountStepper(
                            value: $count, unit: countWord, in: 0.25...20, step: 0.5, text: { journal.number($0) })
                    }
                }
            }
        } else {
            let unasked = trouble != nil && unread != nil
            FlowPage(
                trouble != nil ? "That photo wasn't read" : target.isFood ? "No figures on that label" : "Nothing to log on that label",
                back: { readAgain() }, leave: leave,
                primary: FlowAction(unasked ? "Try again" : "Try another photo", enabled: !reading) { if unasked { read { unread } } else { readAgain() } },
                secondary: unasked || conversation == nil ? nil : unread.map { photo in FlowAction("Send it to your coach") { tellCoach(photo) } }
            ) {
                VStack(alignment: .leading, spacing: Space.l) {
                    if let unread { PhotoThumb(photo: unread, side: 260, whole: true).frame(maxWidth: .infinity) }
                    if reading { LensWorking(word: "Reading") } else if let trouble { Text(trouble).type(TypeScale.bodyL) }
                }
            }
        }
    }

    /// The title when the label carries no name.
    private var unnamed: String {
        fields?.abv != nil ? "A drink" : fields?.hasCaffeine == true ? "Caffeine" : "Nicotine"
    }

    /// What was read, large, and for a drink what the amount chosen comes to.
    private var figures: some View {
        AdaptiveRow(spacing: Space.xxl) {
            if let abv = fields?.abv {
                figure("\(journal.number(abv))%", "alcohol")
                if !target.isAmount, let (value, words) = strength?.comesTo(target.isLog ? count : 1) {
                    figure(journal.number(value), words)
                }
            } else if let mg = result.fields.caffeineMg ?? result.fields.per100[Nutrient.caffeineMg.rawValue] {
                VStack(alignment: .leading, spacing: Space.s) {
                    figure(journal.number((target.isLog && !result.fields.unsized ? count : 1) * mg), "mg caffeine")
                    if !holding.isEmpty { Text(holding).type(TypeScale.bodyL, .muted) }
                }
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

    /// "500 ml · 15 kcal": what the caffeine was worked out from, and what else goes in the log; "in 100 ml" until its size is known.
    private var holding: String {
        let read = result.fields, n = target.isLog ? count : 1
        let kcal = { (v: Double?) in v.map { "\(journal.number($0.rounded())) kcal" } }
        let words = read.unsized ? ["in 100 ml", kcal(read.per100[Nutrient.kcal.rawValue])]
            : read.whole.map { ["\(journal.number($0.ml * n)) ml", kcal($0.nutrients[Nutrient.kcal.rawValue].map { $0 * n })] } ?? []
        return words.compactMap(\.self).joined(separator: " · ")
    }

    private static let sizes: [Double] = [250, 330, 440, 500]

    private var size: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            Text("How big is it?").type(TypeScale.body, .muted)
            WordFlow(spacing: Space.xs) {
                ForEach(Self.sizes, id: \.self) { ml in
                    WordChip("\(journal.number(ml)) ml", selected: !sizing && holds == ml) { (holds, sizing) = (ml, false) }
                }
                WordChip("Other", selected: sizing, says: "Another size") { (holds, sizing) = (holds ?? 500, true) }
            }
            if sizing {
                AmountStepper(value: Binding { holds ?? 500 } set: { holds = $0 }, unit: "ml", in: 20...2000, step: 10, text: { journal.number($0) })
            }
        }
        .changes(on: holds)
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
        if let ml = serving ?? habit?.strength?.servingMl { return ml }
        if target.isAmount { return nil }
        guard let abv = fields?.abv else { return nil }
        if abv >= 20 { return 25 }
        if abv >= 8, (fields?.volumeMl ?? 1000) > 500 { return 175 }
        return fields?.volumeMl ?? 330
    }

    private var primary: FlowAction {
        switch target {
        case .log:
            return FlowAction(logWords, enabled: !saving && habit != nil && !result.fields.unsized) { if let habit { Task { await log(habit) } } }
        case .meal, .food:
            return FlowAction("Try another photo") { readAgain() }
        case .habitStrength, .amount:
            let figure = journal.strengthFigure(abv: fields?.abv, caffeineMg: result.fields.caffeineMg)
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
                    newName = result.fields.name ?? ""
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
            (kind, words) = (.alcohol, StrengthKind.alcohol.words)
        } else if fields.hasCaffeine {
            (kind, words) = (.caffeine, StrengthKind.caffeine.words)
        } else if fields.nicotineMg != nil {
            (kind, words) = (.nicotine, Self.nicotineWords)
        } else {
            return []
        }
        let known = open.filter { h in
            h.category == kind || (h.strength.map { kind == .alcohol ? $0.unit != .mg : kind == .caffeine && $0.unit == .mg } ?? false)
        }
        if !known.isEmpty { return known }
        return open.filter { StrengthKind.says($0.name, words) }
    }

    private static let nicotineWords = ["vape", "vaping", "cig", "smok", "nicotine", "gum", "snus", "pouch", "patch", "tobacco"]

    private var namePage: some View {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        return FlowPage(
            "What's it called?", eyebrow: "Label", back: { step = .result }, leave: leave,
            primary: FlowAction(trimmed.isEmpty ? "Add" : "Add \(trimmed)", enabled: !trimmed.isEmpty && !saving) {
                Task { await create(trimmed) }
            }
        ) {
            KitField("Wine, beer, coffee", text: $newName).startsTyping().submitLabel(.done)
        }
    }

    // MARK: Writes

    private var day: DayKey {
        switch target {
        case .log(let day), .meal(let day), .amount(_, let day): day
        case .habitStrength, .food: journal.day
        }
    }

    /// Logs what the page shows: one event, the drink by its name with its figures, counted as the habit's, and the drink kept
    /// so that next time its name is enough. With no name or no size, an entry with its strength alone, which a habit that
    /// has none takes for its own.
    private func log(_ habit: Habit) async {
        saving = true
        defer { saving = false }
        let quantity = result.quantity(count, of: habit.strength)
        if var item = result.item(count, countedAs: habit.id, habit.strength) {
            var food = result.fields.food(name: item.name)
            if result.fields.abv != nil { food.serving = servingMl }
            let kept = await journal.quietly(FoodSave.self, food)
            if kept?.outcome != .applied { item.food = nil }
            let receipt = await journal.run(
                MealLog.self, .init(day: day.text, time: journal.timeWords(journal.defaultTime(on: day) ?? journal.clock()), text: item.name, items: [item]),
                confirmed: true)
            guard let receipt, receipt.outcome == .applied else { return }
            journal.alsoUndoes(kept?.undo)
            journal.flashRow(habit.id)
            return navigator.askMood(after: receipt, of: habit.id, in: journal, settings: app.settings)
        }
        if habit.strength == nil, let strength {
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
        navigator.askMood(after: receipt, of: habit.id, in: journal, settings: app.settings)
    }

    private func create(_ name: String) async {
        saving = true
        let word = servingWord
        let category: HabitCategory? =
            fields?.abv != nil ? .alcohol : fields?.hasCaffeine == true ? .caffeine : fields?.nicotineMg != nil ? .nicotine : nil
        var input = HabitCreate.Input(
            name: name, unit: word == nil ? "drink" : "item", unitLabel: word.map { $0 == "glass" ? "glasses" : "\($0)s" },
            unitSingular: word, strength: strength)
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
        .buttonStyle(SkinPress(.glyph))
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .accessibilityLabel("Read the label")
    }
}
