import Actions
import Engine
import Kit
import Store
import SwiftUI

extension EnvironmentValues {
    /// The ladder table the pages read: the bundle's, which renders swap for a made-up one.
    @Entry var ladderTable: LadderTable = LadderCharts.table
}

/// The children the plan feeds; each opens its page.
struct ChildrenScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        let children = journal.children
        Page(
            "Food settings", back: { navigator.back() },
            trailing: {
                if !children.isEmpty, children.count < ChildWords.most {
                    FoodAddButton("Add a child") { navigator.start(.childEdit(id: nil)) }
                }
            }
        ) {
            Text("Children").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            if children.isEmpty {
                EmptyPlace("No children yet", art: .child, action: ("Add a child", { navigator.start(.childEdit(id: nil)) }))
            } else {
                RowGroup {
                    ForEach(children, id: \.id) { child in
                        LinkRow(child.value.name, value: ChildWords.age(child.value, journal)) { navigator.open(.child(id: child.id)) }
                    }
                }
            }
        }
    }
}

enum ChildrenNeeds {
    /// The confirm Need can only be answered against a checked chart this build holds, so it is raised only once
    /// the table has one.
    static var built: Set<NeedKind> { LadderCharts.table.hasChecked ? [.ladderConfirm] : [] }
}

enum ChildWords {
    static let most = DependentBounds.children

    /// "3 years", or months under two years.
    @MainActor static func age(_ child: Dependent, _ journal: JournalModel) -> String? {
        guard let born = DayKey(parsing: child.born) else { return nil }
        let months = ChildFood.ageMonths(born: born, today: journal.today)
        if months >= 24 { return "\(months / 12) years" }
        return months == 1 ? "1 month" : "\(months) months"
    }

    static func allergic(_ child: Dependent) -> Bool { ChildFood.allergicToMilk(child) }

    /// The ladder row's value: the step, and why it does not act when it does not.
    static func ladder(_ child: Dependent, table: LadderTable, gate: LadderGate) -> String {
        guard let step = child.ladder?.step, step > 0 else { return "Not on it" }
        switch MilkLadder.state(child, table: table, gate: gate) {
        case .off: return "Not on it"
        case .acting: return "Step \(step)"
        case .unconfirmed:
            return table.hasChecked
                ? "Step \(step), not in use yet: confirm with the chart your clinician gave you" : "Step \(step), not in use yet"
        case .chartUnchecked: return "Step \(step), not in use yet"
        case .notAdvised: return "Step \(step), not in use: only a dietitian's or doctor's step acts"
        case .noBakedMilk: return "Step \(step), not in use: no baked milk"
        case .waitsForGate: return "Step \(step). Takes effect when both phones run the new app"
        }
    }

    static func by(_ by: LadderBy) -> String {
        switch by {
        case .dietitian: "Dietitian"
        case .doctor: "Doctor"
        case .parent: "Me"
        }
    }

    static func kind(_ kind: AllergyKind) -> String {
        switch kind {
        case .ige: "Quick (IgE)"
        case .nonIge: "Delayed (non-IgE)"
        case .unknown: "Not sure"
        }
    }

    static func milk(_ kind: MilkKind) -> String {
        switch kind {
        case .breast: "Breast milk"
        case .formula: "Formula"
        case .plant: "Plant drink"
        case .cows: "Cow’s milk"
        case .none: "None"
        }
    }

    static func plant(_ drink: PlantDrink) -> String { drink.rawValue.capitalizedFirst }

    /// "Formula, Nutramigen, about 600 ml a day".
    static func milk(_ milk: MainMilk) -> String {
        [Self.milk(milk.kind), milk.formula, milk.plant.map(plant), milk.ml.map { "about \($0) ml a day" }].compactMap { $0 }.joined(separator: ", ")
    }

    /// The milk allergy among a child's.
    static func milkAllergy(_ child: Dependent) -> ChildAllergyEntry? {
        child.allergies.first { ChildFood.canonicalAllergen($0.name) == "milk" }
    }

    static let weekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    /// "Tue 8", "Sat 12".
    static func day(_ text: String) -> String {
        guard let day = DayKey(parsing: text) else { return text }
        return "\(weekdays[day.weekdayIndex]) \(day.day)"
    }
}

/// One child: allergies and the milk ladder set here and nowhere else, then food and texture.
struct ChildScreen: View {
    let childID: String
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.ladderTable) private var table
    @State private var removing = false

    var body: some View {
        Page("Children", back: { navigator.back() }) {
            if let child = journal.children.first(where: { $0.id == childID })?.value {
                Text(child.name).type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
                RowGroup {
                    LinkRow("Born", value: ChildWords.age(child, journal)) { navigator.start(.childEdit(id: childID, at: .born)) }
                    LinkRow("Allergies", value: child.allergies.isEmpty ? "None" : child.allergies.map(\.name).joined(separator: ", ")) {
                        navigator.start(.childEdit(id: childID, at: .allergies))
                    }
                    if let milk = ChildWords.milkAllergy(child) {
                        LinkRow("How the milk allergy shows", value: ChildWords.kind(milk.kind)) {
                            navigator.start(.childEdit(id: childID, at: .milkKind))
                        }
                        LinkRow("Other words for milk", value: milk.aliases.isEmpty ? "None" : milk.aliases.joined(separator: ", ")) {
                            navigator.start(.childEdit(id: childID, at: .milkWords))
                        }
                        LinkRow("Milk ladder", value: ChildWords.ladder(child, table: table, gate: journal.ladderGate)) {
                            navigator.start(.ladderStep(childID: childID))
                        }
                    }
                    LinkRow("Food and texture", value: child.texture.map(ChildEditFlow.textureWords)) {
                        navigator.start(.childEdit(id: childID, at: .texture))
                    }
                    LinkRow("Main milk", value: child.mainMilk.map(ChildWords.milk) ?? "Not said") {
                        navigator.start(.childEdit(id: childID, at: .mainMilk))
                    }
                    LinkRow("Supplements", value: child.supplements.isEmpty ? "None" : child.supplements.joined(separator: ", ")) {
                        navigator.start(.childEdit(id: childID, at: .supplements))
                    }
                    LinkRow("What their clinician said", value: child.notes ?? "Nothing yet") {
                        navigator.start(.childEdit(id: childID, at: .notes))
                    }
                }
                RowGroup { LinkRow("Remove \(child.name)", ink: .danger, chevron: false) { removing = true } }
                    .asks(
                        "Remove \(child.name)?", isPresented: $removing,
                        AskAnswer("Remove", danger: true) {
                            Task {
                                let receipt = await journal.run(ChildRemove.self, .init(childId: childID), confirmed: true)
                                if receipt?.outcome == .applied { navigator.back() }
                            }
                        })
            }
        }
    }
}

/// A child as a form, a page a question: who they are, what keeps them safe, how they eat. `childID` nil adds one;
/// editing, every page can save. Their milk, supplements and clinician's words are each opened from the child's page.
struct ChildEditFlow: View {
    let childID: String?
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look

    enum Step: Hashable {
        case name, born, eats, snacks, allergies, milkKind, milkWords, mayContain, soya, bakedMilk, checked, texture, dislikes, nameToCoach
        case mainMilk, formula, plant, milkAmount, supplements, notes
    }

    private let opened: Step
    @State private var step: Step
    @State private var name = ""
    @State private var born = Date(timeIntervalSince1970: 0)
    @State private var allergies: [ChildClinical.Allergy] = []
    @State private var other = ""
    @State private var mayContain: MayContain?
    @State private var texture: FoodTexture?
    @State private var eats: Bool?
    @State private var snacks: Int64?
    @State private var soya = "unset"
    @State private var bakedMilk = "unset"
    @State private var checked: [String] = []
    @State private var checkedInput = ""
    @State private var dislikes = ""
    @State private var nameToCoach = false
    @State private var mainMilk: MilkKind?
    @State private var formula = ""
    @State private var plant: PlantDrink?
    @State private var ml = ""
    @State private var milkWords = ""
    @State private var supplements = ""
    @State private var notes = ""
    @State private var filled = false
    @State private var saving = false

    init(childID: String?, step: Step = .name) {
        self.childID = childID
        opened = step
        _step = State(initialValue: step)
    }

    static let common = ["Milk", "Egg", "Soya", "Peanut", "Tree nuts", "Sesame", "Wheat", "Fish"]

    static func textureWords(_ t: FoodTexture) -> String {
        switch t {
        case .smooth: "Smooth"
        case .mashed: "Mashed"
        case .soft: "Soft pieces"
        case .family: "Family food"
        }
    }

    private var child: Dependent? { journal.children.first { $0.id == childID }?.value }
    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var milk: Bool { allergies.contains { ChildFood.canonicalAllergen($0.name) == "milk" } }
    private var steps: [Step] {
        switch opened {
        case .supplements: [.supplements]
        case .notes: [.notes]
        case .milkWords: [.milkWords]
        case .mainMilk, .formula, .plant, .milkAmount:
            [.mainMilk] + (mainMilk == .formula ? [.formula] : mainMilk == .plant ? [.plant] : [])
                + ([.formula, .plant, .cows].contains(mainMilk) ? [.milkAmount] : [])
        default: whole
        }
    }

    private var whole: [Step] {
        [.name, .born, .eats] + (eats == false ? [] : [.snacks]) + [.allergies] + (milk ? [.milkKind, .mayContain, .soya, .bakedMilk, .checked] : [])
            + [.texture, .dislikes, .nameToCoach]
    }
    private var index: Int { steps.firstIndex(of: step) ?? 0 }
    private var leave: FlowAction { FlowAction("Close") { navigator.endFlow() } }
    private var back: (() -> Void)? { index == 0 ? nil : { step = steps[index - 1] } }
    private var lastTitle: String { childID == nil ? "Add \(trimmed)" : "Save" }
    /// Editing a child, any page saves.
    private var saveNow: FlowAction? {
        childID == nil || index + 1 == steps.count ? nil : FlowAction("Save", enabled: !saving && !trimmed.isEmpty) { Task { await save() } }
    }

    private func next() {
        if index + 1 < steps.count { step = steps[index + 1] } else { Task { await save() } }
    }

    var body: some View {
        FlowSteps(step) { shown in
            switch shown {
            case .name: namePage
            case .born: bornPage
            case .allergies: allergyPage
            case .milkKind: milkKindPage
            case .milkWords:
                listPage("Other words for milk to watch for?", "Casein, whey", $milkWords, longest: DependentBounds.allergyName, most: DependentBounds.aliases)
            case .mainMilk: mainMilkPage
            case .formula: formulaPage
            case .plant: plantPage
            case .milkAmount: milkAmountPage
            case .supplements:
                listPage("Any supplements?", "Vitamin D drops", $supplements, longest: DependentBounds.supplement, most: DependentBounds.supplements)
            case .notes: notesPage
            case .mayContain: mayContainPage
            case .texture: texturePage
            case .eats: eatsPage
            case .snacks: snacksPage
            case .soya: triPage("Can they have soya?", $soya)
            case .bakedMilk: triPage("Can they have baked milk?", $bakedMilk)
            case .checked: checkedPage
            case .dislikes: dislikesPage
            case .nameToCoach: nameToCoachPage
            }
        }
        .onAppear(perform: fill)
    }

    private var namePage: some View {
        FlowPage(
            "What's their name?", page: index, of: steps.count, leave: leave,
            primary: FlowAction("Next", enabled: !trimmed.isEmpty, action: next), secondary: saveNow
        ) {
            KitField("Name", text: $name).startsTyping().submitLabel(.next).onSubmit { if !trimmed.isEmpty { next() } }
        }
    }

    private var bornPage: some View {
        FlowPage(
            "When were they born?", page: index, of: steps.count, back: back, leave: leave,
            primary: FlowAction("Next", action: next), secondary: saveNow
        ) {
            MonthGridPicker(day: journal.day(of: $born), through: journal.today, years: true)
        }
    }

    private var allergyPage: some View {
        FlowPage(
            "Any allergies?", page: index, of: steps.count, back: back, leave: leave,
            primary: FlowAction(allergies.isEmpty ? "None" : "Next", action: next), secondary: saveNow
        ) {
            VStack(alignment: .leading, spacing: ChoiceRow.gap) {
                ForEach(Self.common + typed, id: \.self) { word in
                    ChoiceRow(word, selected: allergies.contains { $0.name.lowercased() == word.lowercased() }) { toggle(word) }
                }
                KitField("Another", text: $other).keepsTyping(addOther)
                    .padding(.top, Space.s)
            }
        }
    }

    /// Allergies the parent typed, shown after the common ones.
    private var typed: [String] {
        allergies.map(\.name).filter { n in !Self.common.contains { $0.lowercased() == n.lowercased() } }
    }

    private func addOther() -> Bool {
        let t = other.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty, !allergies.contains(where: { $0.name.lowercased() == t.lowercased() }) {
            allergies.append(.init(name: t, kind: "unknown"))
        }
        other = ""
        return !t.isEmpty
    }

    private func toggle(_ word: String) {
        if let i = allergies.firstIndex(where: { $0.name.lowercased() == word.lowercased() }) {
            allergies.remove(at: i)
        } else {
            allergies.append(.init(name: word, kind: "unknown"))
        }
    }

    private var mayContainPage: some View {
        FlowPage(
            "Food labelled \u{201C}may contain milk\u{201D}?", page: index, of: steps.count, back: back, leave: leave,
            secondary: saveNow
        ) {
            VStack(spacing: ChoiceRow.gap) {
                ForEach([(MayContain.avoid, "Avoid it"), (.allow, "Allow it"), (.ask, "Ask me each time")], id: \.0) { value, words in
                    ChoiceRow(words, selected: mayContain == value) {
                        mayContain = value
                        next()
                    }
                }
            }
        }
    }

    private var texturePage: some View {
        FlowPage(
            "How do they eat?", page: index, of: steps.count, back: back, leave: leave,
            primary: FlowAction("Next", action: next), secondary: saveNow
        ) {
            VStack(spacing: ChoiceRow.gap) {
                ForEach([FoodTexture.smooth, .mashed, .soft, .family], id: \.self) { t in
                    ChoiceRow(Self.textureWords(t), selected: texture == t) { texture = t }
                }
            }
        }
    }

    private func choices<T: Hashable>(_ title: String, _ options: [(T, String)], selected: T?, pick: @escaping (T) -> Void) -> some View {
        FlowPage(title, page: index, of: steps.count, back: back, leave: leave, secondary: saveNow) {
            VStack(spacing: ChoiceRow.gap) {
                ForEach(options, id: \.0) { value, words in
                    ChoiceRow(words, selected: selected == value) {
                        pick(value)
                        next()
                    }
                }
            }
        }
    }

    private var eatsPage: some View {
        choices("Plan their meals?", [(true, "Yes"), (false, "No")], selected: eats) { eats = $0 }
    }

    private var snacksPage: some View {
        choices("Snacks a day?", [(Int64(0), "None"), (1, "1"), (2, "2")], selected: snacks) { snacks = $0 }
    }

    private func triPage(_ title: String, _ value: Binding<String>) -> some View {
        choices(title, [("yes", "Yes"), ("no", "No"), ("unset", "Not said")], selected: value.wrappedValue) { value.wrappedValue = $0 }
    }

    private var checkedPage: some View {
        FlowPage(
            "Labels you've checked", page: index, of: steps.count, back: back, leave: leave,
            primary: FlowAction(checked.isEmpty ? "None" : "Next", action: next), secondary: saveNow
        ) {
            VStack(alignment: .leading, spacing: ChoiceRow.gap) {
                ForEach(checked, id: \.self) { item in
                    ChoiceRow(item, selected: true) { checked.removeAll { $0 == item } }
                }
                KitField("A product, by name", text: $checkedInput)
                    .keepsTyping {
                        let t = checkedInput.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !t.isEmpty, !checked.contains(t), checked.count < DependentBounds.checked { checked.append(t) }
                        checkedInput = ""
                        return !t.isEmpty
                    }
                    .padding(.top, Space.s)
            }
        }
    }

    private var milkKindPage: some View {
        let at = allergies.firstIndex { ChildFood.canonicalAllergen($0.name) == "milk" }
        return choices(
            "How does the milk allergy show?", [AllergyKind.ige, .nonIge, .unknown].map { ($0, ChildWords.kind($0)) },
            selected: at.flatMap { AllergyKind(rawValue: allergies[$0].kind) }
        ) { kind in if let at { allergies[at].kind = kind.rawValue } }
    }

    private var mainMilkPage: some View {
        FlowPage("What's their main milk?", page: index, of: steps.count, back: back, leave: leave) {
            VStack(spacing: ChoiceRow.gap) {
                ForEach([MilkKind.breast, .formula, .plant, .cows, .none].filter { $0 != .cows || !milk }, id: \.self) { kind in
                    ChoiceRow(ChildWords.milk(kind), selected: mainMilk == kind) {
                        mainMilk = kind
                        next()
                    }
                }
                ChoiceRow("Not said", selected: mainMilk == nil) {
                    mainMilk = nil
                    next()
                }
            }
            .disabled(saving)
        }
    }

    private var plantPage: some View {
        choices(
            "Which drink?", [PlantDrink.oat, .soya, .pea, .coconut, .almond, .hemp, .other].filter { $0 != .soya || soya != "no" }.map { ($0, ChildWords.plant($0)) },
            selected: plant
        ) { plant = $0 }
    }

    private var formulaPage: some View {
        FlowPage(
            "Which formula?", page: index, of: steps.count, back: back, leave: leave,
            primary: FlowAction("Next", enabled: trimmedUnder(formula, DependentBounds.formula), action: next), secondary: saveNow
        ) {
            KitField("Its name", text: $formula).startsTyping().submitLabel(.next).onSubmit(next)
        }
    }

    private var amount: Int64? { Int64(ml.trimmingCharacters(in: .whitespaces)) }

    private var milkAmountPage: some View {
        let blank = ml.trimmingCharacters(in: .whitespaces).isEmpty
        return FlowPage(
            "About how much a day?", page: index, of: steps.count, back: back, leave: leave,
            primary: FlowAction("Save", enabled: !saving && (blank || amount.map { (0...DependentBounds.maxMl).contains($0) } == true)) { Task { await save() } }
        ) {
            VStack(alignment: .leading, spacing: Space.s) {
                KitField("600", text: $ml).startsTyping().keyboardType(.numberPad)
                Text("ml").type(TypeScale.body, .muted)
            }
        }
    }

    private var notesPage: some View {
        FlowPage(
            "What did their clinician say?", page: index, of: steps.count, back: back, leave: leave,
            primary: FlowAction("Save", enabled: !saving && trimmedUnder(notes, DependentBounds.notes)) { Task { await save() } }
        ) {
            KitField("Start with baked milk in May", text: $notes, kind: .long).startsTyping()
        }
    }

    /// Several things in a line, a comma between them.
    private func listPage(_ title: String, _ prompt: String, _ text: Binding<String>, longest: Int, most: Int) -> some View {
        let items = Self.list(text.wrappedValue)
        return FlowPage(
            title, page: index, of: steps.count, back: back, leave: leave,
            primary: FlowAction("Save", enabled: !saving && items.count <= most && items.allSatisfy { $0.utf16.count <= longest }) { Task { await save() } }
        ) {
            KitField(prompt, text: text).startsTyping().submitLabel(.done).onSubmit { Task { await save() } }
        }
    }

    private static func list(_ text: String) -> [String] {
        text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    private func trimmedUnder(_ text: String, _ longest: Int) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).utf16.count <= longest
    }

    private var dislikesPage: some View {
        FlowPage(
            "Anything they won't eat?", page: index, of: steps.count, back: back, leave: leave,
            primary: FlowAction(dislikes.trimmingCharacters(in: .whitespaces).isEmpty ? "None" : "Next", action: next),
            secondary: saveNow
        ) {
            KitField("Mushrooms, peas", text: $dislikes).startsTyping()
        }
    }

    private var nameToCoachPage: some View {
        FlowPage(
            "Tell the coach their name?", page: index, of: steps.count, back: back, leave: leave,
            primary: FlowAction(lastTitle, enabled: !saving && !trimmed.isEmpty) { Task { await save() } }
        ) {
            VStack(spacing: ChoiceRow.gap) {
                ChoiceRow("Yes", selected: nameToCoach) { nameToCoach = true }
                ChoiceRow("No", selected: !nameToCoach) { nameToCoach = false }
            }
        }
    }

    private func fill() {
        guard !filled else { return }
        filled = true
        born = journal.days.start(of: journal.today.adding(days: -730))
        guard let child else { return }
        name = child.name
        if let day = DayKey(parsing: child.born) { born = journal.days.start(of: day) }
        allergies = child.allergies.map { .init(name: $0.name, kind: $0.kind.rawValue) }
        mayContain = child.mayContain
        texture = child.texture
        eats = child.eats
        snacks = child.snacks
        soya = child.soya.map { $0 ? "yes" : "no" } ?? "unset"
        bakedMilk = child.bakedMilk.map { $0 ? "yes" : "no" } ?? "unset"
        checked = child.checked
        dislikes = child.dislikes ?? ""
        nameToCoach = child.nameToCoach
        mainMilk = child.mainMilk?.kind
        formula = child.mainMilk?.formula ?? ""
        plant = child.mainMilk?.plant
        ml = child.mainMilk?.ml.map(String.init) ?? ""
        milkWords = ChildWords.milkAllergy(child)?.aliases.joined(separator: ", ") ?? ""
        supplements = child.supplements.joined(separator: ", ")
        notes = child.notes ?? ""
    }

    private func save() async {
        saving = true
        defer { saving = false }
        let details = ChildDetails(
            name: trimmed, born: journal.days.day(containing: born).text, texture: texture?.rawValue, dislikes: dislikes, notes: notes,
            snacks: snacks, eats: eats ?? true)
        var allergies = allergies
        if let at = allergies.firstIndex(where: { ChildFood.canonicalAllergen($0.name) == "milk" }) { allergies[at].aliases = Self.list(milkWords) }
        let amounts = [.formula, .plant, .cows].contains(mainMilk) ? amount : nil
        let clinical = ChildClinical(
            allergies: allergies, mayContain: milk ? mayContain?.rawValue : nil, soya: milk ? soya : nil,
            bakedMilk: milk ? bakedMilk : nil, checked: milk ? checked : nil, nameToCoach: nameToCoach,
            mainMilk: .init(
                kind: mainMilk?.rawValue ?? "unset", formula: mainMilk == .formula ? formula : nil, plant: mainMilk == .plant ? plant?.rawValue : nil,
                ml: amounts),
            supplements: Self.list(supplements))
        let receipt = await journal.run(ChildSave.self, .init(childId: childID, details: details, clinical: clinical))
        if receipt?.outcome == .applied { navigator.endFlow() }
    }
}

/// The milk-ladder step: pick it; a lower one saves at once and takes the child off any planned meal it no longer
/// allows (in a household with no connection, on this phone until it is saved); a higher one opens the confirm
/// page, which alone saves it.
struct LadderStepFlow: View {
    let childID: String
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.ladderTable) private var table
    @Environment(\.look) private var look

    enum Stage: Hashable {
        case pick
        case confirm(step: Int64)
        /// After a lowering: the meals that need a swap, whether taking them off the plan was reached, and whether
        /// the lowering is held on this phone until the household can be reached.
        case lowered(swaps: [PlannedMealRef], reached: Bool, held: Bool = false)
        /// The lowering itself was not saved.
        case notSaved
    }

    @State private var stage: Stage

    init(childID: String, stage: Stage = .pick) {
        self.childID = childID
        _stage = State(initialValue: stage)
    }

    private var child: Dependent? { journal.children.first { $0.id == childID }?.value }
    private var name: String { child?.name ?? "your child" }
    private var current: Int64 { child?.ladder?.step ?? 0 }

    /// The child's own chart when this build holds it, else the table's first.
    private var chart: LadderChart? { child.flatMap { MilkLadder.chart($0, table: table) } ?? table.charts.first }
    private var top: Int { chart?.steps.count ?? Int(DependentBounds.maxLadderStep) }

    var body: some View {
        FlowSteps(stage) { shown in
            switch shown {
            case .pick: pickPage
            case .confirm(let step):
                LadderConfirmPage(childID: childID, step: step, back: { stage = .pick }, done: { navigator.endFlow() })
            case .lowered(let swaps, let reached, let held): loweredPage(swaps: swaps, reached: reached, held: held)
            case .notSaved: notSavedPage
            }
        }
    }

    private var pickPage: some View {
        FlowPage("Which step is \(name) on?", leave: FlowAction("Close") { navigator.endFlow() }) {
            VStack(spacing: ChoiceRow.gap) {
                ChoiceRow("Not on the ladder", selected: current == 0) { pick(0) }
                ForEach(1...top, id: \.self) { step in
                    ChoiceRow(stepWords(step), selected: current == Int64(step)) { pick(Int64(step)) }
                }
            }
        }
    }

    private func stepWords(_ step: Int) -> String {
        guard let chart, step <= chart.steps.count, chart.steps[step - 1].name != "Step \(step)" else { return "Step \(step)" }
        return "Step \(step): \(chart.steps[step - 1].name)"
    }

    private func pick(_ step: Int64) {
        if step == 0 && current == 0 {
            navigator.endFlow()
        } else if step < current {
            Task { await lower(to: step) }
        } else {
            stage = .confirm(step: step)
        }
    }

    private func lower(to step: Int64) async {
        guard let before = child else { return }
        var after = before
        after.ladder?.step = step
        if step == 0 { after.ladder = nil }
        let monday = journal.today.adding(days: -journal.today.weekdayIndex).text
        let plans = journal.mealPlans.filter { $0.value.weekStart >= monday }
        let lowered = await journal.lowerLadder(childID, to: step)
        guard lowered != .notSaved else {
            stage = .notSaved
            return
        }
        var swaps: [PlannedMealRef] = []
        var reached = true
        for plan in plans {
            let off = MilkLadder.afterLowering(
                plan.value, extras: journal.mealExtras(planID: plan.id), childID: childID, before: before, after: after,
                table: table, gate: journal.ladderGate)
            guard !off.isEmpty else { continue }
            swaps += off
            guard lowered == .saved else { continue }
            let receipt = await journal.run(ChildOffMeals.self, .init(childId: childID, planId: plan.id, meals: off.map(\.id)))
            if receipt?.outcome != .applied { reached = false }
        }
        if swaps.isEmpty && lowered == .saved {
            navigator.endFlow()
        } else {
            stage = .lowered(swaps: swaps, reached: reached, held: lowered == .held)
        }
    }

    private func loweredPage(swaps: [PlannedMealRef], reached: Bool, held: Bool) -> some View {
        FlowPage(
            swaps.isEmpty ? (current == 0 ? "Off the ladder" : "Step \(current)") : "Needs a swap",
            lead: held
                ? "Syncs when you're back online."
                : reached ? nil : "Plan not changed. No connection.",
            leave: FlowAction("Close") { navigator.endFlow() }, primary: FlowAction("Done") { navigator.endFlow() }
        ) {
            RowCard {
                ForEach(swaps, id: \.self) { ref in
                    LinkRow(ref.name, value: ChildWords.day(ref.day)) {
                        if let day = DayKey(parsing: ref.day) { navigator.start(.planSlot(day: day, slot: ref.slot.rawValue)) }
                    }
                }
            }
        }
    }

    private var notSavedPage: some View {
        FlowPage(
            "Not saved", lead: journal.shelfHome.shared ? "No connection." : nil,
            leave: FlowAction("Close") { navigator.endFlow() }, primary: FlowAction("Try again") { stage = .pick })
    }
}

/// Confirming a step: the child, the step, what it newly allows from the chart, who advised it. It saves only on
/// "Confirm step N". The "confirm the step" Need opens it at the stored step.
struct LadderConfirmPage: View {
    let childID: String?
    /// Nil: the stored step.
    let step: Int64?
    let back: (() -> Void)?
    let done: () -> Void
    @Environment(JournalModel.self) private var journal
    @Environment(\.ladderTable) private var table
    @Environment(\.walkThroughStep) private var walk
    @State private var by: LadderBy?
    @State private var saving = false

    init(childID: String?, step: Int64? = nil, back: (() -> Void)? = nil, done: @escaping () -> Void) {
        self.childID = childID
        self.step = step
        self.back = back
        self.done = done
    }

    private var child: Dependent? { journal.children.first { $0.id == childID }?.value }
    private var target: Int64 { step ?? child?.ladder?.step ?? 0 }
    /// A step is confirmed only against a checked chart; against an unchecked one it is saved unconfirmed.
    private var chart: LadderChart? {
        (child.flatMap { MilkLadder.chart($0, table: table) } ?? table.charts.first).flatMap { $0.checked ? $0 : nil }
    }
    /// A raise names only what is new above the step that acts now; the Need's confirm names all the step allows.
    private var from: Int {
        guard let child, step != nil else { return 0 }
        return MilkLadder.actingStep(child, table: table, gate: .open)
    }
    private var chosen: LadderBy? { by ?? child?.ladder?.by }

    var body: some View {
        FlowPage(
            "Step \(target) for \(child?.name ?? "your child")", page: walk?.page ?? 0, of: walk?.pages ?? 1,
            back: walk?.back ?? back, leave: WalkThroughStep.leave(walk, done: done),
            primary: FlowAction(chart == nil ? "Save step \(target)" : "Confirm step \(target)", enabled: chosen != nil && !saving) {
                Task { await save() }
            },
            secondary: walk?.more
        ) {
            VStack(alignment: .leading, spacing: 0) {
                if let chart {
                    let allowed = MilkLadder.newlyAllowed(from: from, to: Int(target), chart: chart)
                    if !allowed.isEmpty {
                        Text(from == 0 ? "Allows" : "Newly allows").type(TypeScale.label, .muted)
                        ForEach(allowed, id: \.self) { food in
                            Text(food).type(TypeScale.bodyL).padding(.top, Space.s)
                        }
                    }
                    Text(chart.source).type(TypeScale.bodyS, .muted).padding(.top, Space.l)
                }
                Text("Who advised it?").type(TypeScale.label, .muted).padding(.top, Space.xxl).padding(.bottom, Space.s)
                VStack(spacing: ChoiceRow.gap) {
                    ForEach([LadderBy.dietitian, .doctor, .parent], id: \.self) { who in
                        ChoiceRow(ChildWords.by(who), selected: chosen == who) { by = who }
                    }
                }
            }
        }
    }

    private func save() async {
        guard let childID, let chosen else { return }
        saving = true
        defer { saving = false }
        let ref = chart.map { ChildSetLadder.Input.Chart(id: $0.id, version: Int64($0.version)) }
        let receipt = await journal.run(
            ChildSetLadder.self, .init(childId: childID, step: target, by: chosen, chart: ref, confirm: ref == nil ? nil : target))
        if receipt?.outcome == .applied { done() }
    }
}
