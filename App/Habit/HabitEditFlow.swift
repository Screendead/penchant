import Actions
import Kit
import Store
import SwiftUI

/// A new habit's name and unit, one after the other; or everything an existing habit is set up with on one page, each
/// changed and saved on a page of its own.
struct HabitEditFlow: View {
    enum Step: Hashable { case all, name, unit, strength, line, names, takeOut, price, kind, usual }

    let habitID: String?
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look

    @State private var step: Step
    @State private var name = ""
    @State private var unit: UnitChoice?
    @State private var ownPlural = ""
    @State private var ownSingular = ""
    @State private var filled = false
    /// A new habit's strength, saved with it.
    @State private var strength: StrengthInput?
    @State private var saving = false
    @State private var price = ""
    @State private var currency = ""
    @State private var foodSearch = ""
    /// Health's sheet is up: the switch stays where it was put until it is answered.
    @State private var asking = false
    /// Health said no to the last try.
    @State private var refused = false

    static let allowWords = "Allow it in Health › Sharing › Apps › Penchant."

    /// `step` and `refused` are for renders of the later pages and states.
    init(habitID: String?, step: Step? = nil, refused: Bool = false) {
        self.habitID = habitID
        _step = State(initialValue: step ?? (habitID == nil ? .name : .all))
        _refused = State(initialValue: refused)
    }

    private var habit: Habit? { habitID.flatMap { journal.habit($0) } }
    private var isNew: Bool { habitID == nil }
    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var leave: FlowAction { FlowAction("Close") { navigator.endFlow() } }

    var body: some View {
        FlowSteps(step) { step in
            switch step {
            case .all: allPage
            case .name: namePage
            case .unit: unitPage
            case .strength:
                StrengthFlow(
                    target: .habitStrength(habitID: habitID), name: habit?.name ?? trimmed, one: one,
                    category: habit?.category ?? .other, set: shownStrength, saving: saving,
                    back: { self.step = isNew ? .unit : .all },
                    done: { answer in
                        if isNew {
                            strength = answer.strength
                            self.step = .unit
                        } else {
                            Task { await change { $0.strength = answer.strength.map { .set($0) } ?? .clear } }
                        }
                    })
            case .line: HabitLineFlow(habitID: habitID ?? "", back: { self.step = .all })
            case .names: namesPage
            case .price: pricePage
            case .kind: kindPage
            case .usual: usualPage
            case .takeOut: takeOutPage
            }
        }
        .onAppear(perform: fill)
    }

    // MARK: An existing habit

    @ViewBuilder private var allPage: some View {
        if let habit {
            FlowPage(
                habit.name, eyebrow: "Edit", leave: FlowAction("Done") { navigator.endFlow() },
                secondary: habit.archived
                    ? FlowAction("Bring it back", enabled: !saving) { Task { await archive(false, habit) } }
                    : FlowAction("Archive", enabled: !saving, ink: .danger) { Task { await archive(true, habit) } }
            ) {
                RowCard {
                    LinkRow("Name", value: habit.name) { step = .name }
                    LinkRow("Counted in", value: journal.unitWord(2, of: habit)) { step = .unit }
                    LinkRow("Your line", value: lineWords(habit)) { step = .line }
                    LinkRow("Strength", value: strengthWords) { step = .strength }
                    LinkRow("Price", value: priceWords(habit)) { openPrice(habit) }
                    LinkRow("Kind", value: habit.category.title) { step = .kind }
                    if !habit.locked, journal.isEaten(habit.id) || journal.usual(of: habit.id) != nil {
                        LinkRow("Usual food or drink", value: journal.usual(of: habit.id).map(journal.title) ?? "None") { step = .usual }
                    }
                    if let names = habit.aliases, !names.isEmpty {
                        LinkRow("Other names", value: names.joined(separator: ", ")) { step = .names }
                    }
                    healthRow(habit)
                }
            }
        } else {
            FlowPage("That habit isn't there any more.", leave: leave)
        }
    }

    // MARK: What goes with it

    /// The food that goes in with every tap.
    @ViewBuilder private var usualPage: some View {
        if let habit {
            let now = journal.usual(of: habit.id)
            let choices = journal.savedChoices(picked: now?.food.name) { a in Task { await setUsual(a) } }
            FlowPage(
                "Usual food or drink", eyebrow: habit.name, back: { step = .all }, leave: leave,
                primary: choices.isEmpty ? FlowAction("Add a food") { navigator.start(.foodEdit(id: nil)) } : nil,
                secondary: now == nil ? nil : FlowAction("Clear the usual", enabled: !saving) { Task { await setUsual(nil) } }
            ) {
                VStack(spacing: Space.l) {
                    if choices.count > 8 { KitField("Search your foods", text: $foodSearch) }
                    FoodRows(choices: choices, search: foodSearch).disabled(saving)
                }
            }
        }
    }

    private func setUsual(_ a: FoodAmount?) async {
        guard let habitID else { return }
        saving = true
        defer { saving = false }
        let input = FoodUsual.Input(habitId: habitID, food: a?.food.name, amount: a?.amount, unit: a?.unit)
        if await journal.run(FoodUsual.self, input)?.outcome == .applied { step = .all }
    }

    // MARK: Price and kind

    private func priceWords(_ habit: Habit) -> String {
        guard let cost = habit.costPerUnit, let currency = habit.currency else { return "None" }
        return "\(cost.formatted(.currency(code: currency).locale(journal.locale))) a \(journal.unitWord(1, of: habit))"
    }

    /// In the habit's own currency, else another habit's, else the phone's.
    private func openPrice(_ habit: Habit) {
        price = habit.costPerUnit.map { journal.number($0) } ?? ""
        currency = habit.currency ?? journal.habits.lazy.compactMap(\.currency).first ?? journal.locale.currency?.identifier ?? "GBP"
        step = .price
    }

    private var typedPrice: Double? { Double(price.replacing(",", with: ".").trimmingCharacters(in: .whitespaces)) }

    @ViewBuilder private var pricePage: some View {
        if let habit {
            let empty = price.trimmingCharacters(in: .whitespaces).isEmpty
            FlowPage(
                "What does one \(journal.unitWord(1, of: habit)) cost?", back: { step = .all }, leave: leave,
                primary: FlowAction("Save", enabled: !saving && (empty || (typedPrice ?? 0) > 0) && currency.count == 3) {
                    Task {
                        await change { input in
                            input.costPerUnit = empty ? .clear : typedPrice.map { .set($0) } ?? .keep
                            input.currency = empty ? .clear : .set(currency.uppercased())
                        }
                    }
                }
            ) {
                AdaptiveRow(spacing: Space.s) {
                    KitField("3.50", text: $price).keyboardType(.decimalPad).startsTyping()
                    KitField("GBP", text: $currency).textInputAutocapitalization(.characters).autocorrectionDisabled().frame(width: 110)
                }
            }
        }
    }

    private var kindPage: some View {
        FlowPage("What kind of habit?", back: { step = .all }, leave: leave) {
            VStack(spacing: ChoiceRow.gap) {
                ForEach(HabitCategory.allCases, id: \.self) { kind in
                    ChoiceRow(kind.title, selected: habit?.category == kind) { Task { await change { $0.category = kind.rawValue } } }
                }
            }
        }
    }

    // MARK: Apple Health

    @ViewBuilder private func healthRow(_ habit: Habit) -> some View {
        if let health = journal.habitHealth, health.available, !habit.locked, let kind = HealthWriteKind(habit.strength) {
            SwitchRow("Write to Apple Health", on: healthSwitch(habit, health))
                // A strength that became the other kind needs the other type, asked here beside its switch.
                .task(id: [AnyHashable(kind), health.permission(habit)]) {
                    guard health.chosen.contains(habit.id), health.permission(habit) == .notAsked else { return }
                    refused = !(await health.turnOn(habit))
                }
            // Gone as soon as Health allows it, whatever was refused before.
            if health.permission(habit) == .refused, refused || health.chosen.contains(habit.id) {
                Text(Self.allowWords)
                    .type(TypeScale.body, .muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, Space.s)
            }
        }
    }

    private func healthSwitch(_ habit: Habit, _ health: HabitHealth) -> Binding<Bool> {
        Binding(
            get: { asking || health.isOn(habit) },
            set: { on in
                refused = false
                if on {
                    asking = true
                    Task {
                        refused = !(await health.turnOn(habit))
                        asking = false
                    }
                } else {
                    health.turnOff(habit.id)
                    step = .takeOut
                }
            })
    }

    @ViewBuilder private var takeOutPage: some View {
        if let habit {
            FlowPage(
                "Take \(habit.name)'s \(HealthWriteKind(habit.strength) == .alcohol ? "drinks" : "caffeine") out of Apple Health?",
                back: { step = .all }, leave: leave,
                primary: FlowAction("Take it out", enabled: !saving) { Task { await takeOut(habit) } },
                secondary: FlowAction("Keep it there", enabled: !saving) { step = .all }
            ) {
                if refused { Text(Self.allowWords).type(TypeScale.bodyL, .muted) }
            }
        }
    }

    private func takeOut(_ habit: Habit) async {
        saving = true
        defer { saving = false }
        if await journal.habitHealth?.takeOut(habit.id) == true { step = .all } else { refused = true }
    }

    private func lineWords(_ habit: Habit) -> String {
        guard let line = habit.line else { return "None" }
        return "\(journal.amountWords(line.amount, of: habit)) a \(line.period.rawValue)"
    }

    private var namesPage: some View {
        let names = habit?.aliases ?? []
        return FlowPage("Other names", back: { step = .all }, leave: leave) {
            WordFlow(spacing: Space.xs) {
                ForEach(names, id: \.self) { name in
                    Button {
                        Task { await change(stay: names.count > 1) { $0.aliases = .set(names.filter { $0 != name }) } }
                    } label: {
                        HStack(spacing: Space.xs) {
                            Text(name).type(TypeScale.label)
                            AppIcon(.close, size: Space.m).foregroundStyle(look.palette.muted.color)
                        }
                        .padding(.horizontal, Space.m)
                        .frame(minHeight: Sizes.hitTarget)
                        .overlay {
                            if !look.skin.drawsEdge(.chip) {
                                RoundedRectangle(cornerRadius: look.corner(Radius.pill)).strokeBorder(look.palette.outline.color, lineWidth: 1.5)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(SkinPress(.chip))
                    .accessibilityLabel("Remove \(name)")
                }
            }
            .changes(on: names)
        }
    }

    private func archive(_ away: Bool, _ habit: Habit) async {
        saving = true
        defer { saving = false }
        let ref = HabitRef(habitId: habit.id)
        let receipt =
            away
            ? await journal.run(HabitArchive.self, ref, confirmed: true)
            : await journal.run(HabitUnarchive.self, ref, confirmed: true)
        guard receipt?.outcome == .applied else { return }
        // Its page goes with it.
        if away, navigator.path.last == .habit(id: habit.id) { navigator.back() }
        navigator.endFlow()
    }

    /// Saves one change and goes back to the page of them all, or stays.
    private func change(stay: Bool = false, _ edit: (inout HabitEdit.Input) -> Void) async {
        guard let habitID else { return }
        saving = true
        defer { saving = false }
        var input = HabitEdit.Input(habitId: habitID)
        edit(&input)
        if await journal.run(HabitEdit.self, input, confirmed: true)?.outcome == .applied, !stay { step = .all }
    }

    // MARK: Name and unit

    private var namePage: some View {
        FlowPage(
            "What's it called?", page: 0, of: isNew ? 2 : 1, back: isNew ? nil : { step = .all }, leave: leave,
            primary: isNew
                ? FlowAction("Next", enabled: !trimmed.isEmpty) { step = .unit }
                : FlowAction("Save", enabled: !trimmed.isEmpty && trimmed != habit?.name && !saving) { saveName() }
        ) {
            KitField("Coffee, gum, wine", text: $name).startsTyping()
                .submitLabel(isNew ? .next : .done)
                .onSubmit { if !trimmed.isEmpty { if isNew { step = .unit } else { saveName() } } }
        }
    }

    private func saveName() { Task { await change { $0.name = trimmed } } }

    private var unitPage: some View {
        FlowPage(
            "What do you count?", page: 1, of: isNew ? 2 : 1, back: { step = isNew ? .name : .all }, leave: leave,
            primary: FlowAction(isNew ? "Add \(trimmed)" : "Save", enabled: canSave) { Task { await saveUnit() } }
        ) {
            VStack(alignment: .leading, spacing: ChoiceRow.gap) {
                ForEach(UnitChoice.all) { choice in
                    ChoiceRow(choice.title, selected: unit == choice) { unit = choice }
                }
                if unit == .own {
                    VStack(alignment: .leading, spacing: Space.s) {
                        KitField("Several: sticks", text: $ownPlural).startsTyping()
                        KitField("One: stick", text: $ownSingular)
                    }
                    .padding(.top, Space.s)
                    .transition(.opacity)
                }
            }
            .changes(on: unit)
            if isNew { LinkRow("Strength", value: strengthWords) { step = .strength }.padding(.top, Space.xl) }
        }
    }

    private var shownStrength: StrengthInput? { strength ?? habit?.strength.map(StrengthInput.init) }

    /// "13.5%, 175 ml", "80 mg caffeine", "None".
    private var strengthWords: String {
        guard let shown = shownStrength else { return "None" }
        let words = [
            journal.strengthFigure(abv: shown.abv, caffeineMg: shown.caffeineMg), shown.servingMl.map { "\(journal.number($0)) ml" },
        ].compactMap { $0 }
        return words.isEmpty ? "None" : words.joined(separator: ", ")
    }

    /// One of what the habit is counted in.
    private var one: String? {
        habit.map(\.oneWord) ?? stored.flatMap { Habit.oneWord(unit: $0.unit, plural: $0.plural, singular: $0.singular) }
    }

    private var canSave: Bool {
        guard !trimmed.isEmpty, let unit, !saving else { return false }
        return unit != .own || !ownPlural.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private func fill() {
        guard !filled else { return }
        filled = true
        guard let habit else { return }
        name = habit.name
        unit = UnitChoice.matching(habit)
        if unit == .own {
            ownPlural = habit.unitLabel ?? ""
            ownSingular = habit.unitSingular ?? ""
        }
    }

    /// The chosen unit as stored: the unit name and the own words, nil words meaning none.
    private var stored: (unit: HabitUnit, plural: String?, singular: String?)? {
        guard let unit else { return nil }
        if unit == .own {
            let plural = ownPlural.trimmingCharacters(in: .whitespaces)
            let singular = ownSingular.trimmingCharacters(in: .whitespaces)
            return (.item, plural.isEmpty ? nil : plural, singular.isEmpty ? nil : singular)
        }
        return (unit.unit, unit.plural, unit.singular)
    }

    private func saveUnit() async {
        guard let stored else { return }
        if let habit {
            return await change { input in
                if stored.unit != habit.unit { input.unit = stored.unit.rawValue }
                if stored.plural != habit.unitLabel { input.unitLabel = stored.plural.map { .set($0) } ?? .clear }
                if stored.singular != habit.unitSingular { input.unitSingular = stored.singular.map { .set($0) } ?? .clear }
            }
        }
        saving = true
        defer { saving = false }
        let receipt = await journal.run(
            HabitCreate.self,
            .init(
                name: trimmed, unit: stored.unit.rawValue, unitLabel: stored.plural, unitSingular: stored.singular,
                category: BackupRestore.guessCategory(trimmed).rawValue,
                strength: strength),
            confirmed: true)
        if receipt?.outcome == .applied { navigator.endFlow() }
    }
}

/// The units offered on the second page; anything else is the person's own words over plain items.
private enum UnitChoice: String, Identifiable, CaseIterable {
    case times, cups, glasses, drinks, puffs, minutes, hours, own

    static let all = allCases
    var id: String { rawValue }

    var title: String { self == .own ? "Something else" : rawValue.capitalized }

    var unit: HabitUnit {
        switch self {
        case .times: .time
        case .drinks: .drink
        case .puffs: .puff
        case .minutes: .minute
        case .hours: .hour
        case .cups, .glasses, .own: .item
        }
    }

    var plural: String? {
        switch self {
        case .cups: "cups"
        case .glasses: "glasses"
        default: nil
        }
    }

    var singular: String? {
        switch self {
        case .cups: "cup"
        case .glasses: "glass"
        default: nil
        }
    }

    static func matching(_ habit: Habit) -> UnitChoice {
        allCases.first {
            $0 != .own && $0.unit == habit.unit && $0.plural == habit.unitLabel
                && ($0.plural == nil || $0.singular == habit.unitSingular)
        } ?? .own
    }
}

extension HabitCategory {
    var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
}
