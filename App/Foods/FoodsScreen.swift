import Actions
import Engine
import Kit
import Store
import SwiftUI

/// Saved foods, the most recently used first; each opens its edit flow.
struct FoodsScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    @State private var search = ""

    var body: some View {
        let foods = Array(journal.coachState.foods.reversed())
        Page(
            "Food", back: { navigator.back() },
            trailing: { if !foods.isEmpty { FoodAddButton("Add a food") { navigator.start(.foodEdit(id: nil)) } } }
        ) {
            Text("Saved foods").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            if foods.isEmpty {
                EmptyPlace("No saved foods yet", art: .card, action: ("Add a food", { navigator.start(.foodEdit(id: nil)) }))
            } else {
                KitField("Search your foods", text: $search).padding(.top, Space.l)
                FoodRows(
                    choices: foods.map { food in
                        FoodChoice(
                            id: food.key, name: food.name, also: food.brand, detail: FoodWords.summary(food, journal), counts: food.counts?.habits.map(\.habit) ?? [],
                            opens: true
                        ) { navigator.open(.food(food.name)) }
                    }, search: search
                )
                .padding(.top, Space.m)
            }
        }
    }
}

/// How a saved food reads: "Brand · 120 kcal · 4 g protein · per 100 g", and 1 mg of caffeine or 1 g of alcohol or more.
/// "~" marks an estimate.
enum FoodWords {
    @MainActor static func summary(_ food: CoachState.Food, _ journal: JournalModel) -> String {
        let mark = food.source == .estimate ? "~" : ""
        let known = food.per100.values
        func figure(_ n: Nutrient, _ word: String, to places: Double = 1) -> String? {
            known[n].flatMap { $0 >= 1 ? "\(mark)\(journal.number(($0 * places).rounded() / places)) \(word)" : nil }
        }
        let figures = [
            known[.kcal].map { "\(mark)\(journal.number($0.rounded())) kcal" }, figure(.proteinG, "g protein", to: 10),
            figure(.caffeineMg, "mg caffeine"), figure(.alcoholG, "g alcohol", to: 10),
        ].compactMap(\.self)
        return [
            food.brand, figures.isEmpty ? "No energy or protein" : figures.joined(separator: " · "),
            food.weightless ? "a serving" : "per 100 \(food.unit.rawValue)", food.batch == nil ? nil : "batch",
        ].compactMap(\.self).joined(separator: " · ")
    }
}

/// A saved food by hand or from a label: its name, what the figures are for, and the figures. `foodID` is the
/// saved food's name; nil makes a new one.
struct FoodEditFlow: View {
    let foodID: String?
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look

    enum Basis: Hashable { case per100g, per100ml, serving }

    /// The figures asked for; any other a food holds is kept as it is.
    static let shown: [(Nutrient, String)] = [
        (.kcal, "Energy, kcal"), (.proteinG, "Protein, g"), (.carbG, "Carbohydrate, g"), (.sugarG, "of which sugars, g"),
        (.fatG, "Fat, g"), (.satFatG, "of which saturates, g"), (.fibreG, "Fibre, g"), (.saltG, "Salt, g"), (.caffeineMg, "Caffeine, mg"),
    ]

    @State private var page: Int
    @State private var name = ""
    @State private var basis: Basis = .per100g
    @State private var servingText = ""
    @State private var brand = ""
    @State private var packText = ""
    /// Any other nutrient the food holds or the person added.
    @State private var more: [Nutrient] = []
    @State private var estimate = false
    @State private var servingUnit: CoachState.FoodUnit = .g
    @State private var figures: [Nutrient: String] = [:]
    @State private var filled = false
    @State private var saving = false

    /// `page` is for renders of the later pages.
    init(foodID: String?, page: Int = 0) {
        self.foodID = foodID
        _page = State(initialValue: page)
    }

    private var food: CoachState.Food? {
        foodID.flatMap { id in journal.coachState.foods.first { $0.name.lowercased() == id.lowercased() } }
    }
    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        FlowSteps(page) { shown in
            switch shown {
            case 0: namePage
            case 1: basisPage
            case 2: figuresPage
            case 4: anotherPage
            default: LabelFlow(target: .food, back: { page = 0 }, done: { read in take(read.fields) })
            }
        }
        .onAppear(perform: fill)
    }

    private var close: FlowAction { FlowAction("Close") { navigator.endFlow() } }

    private var namePage: some View {
        FlowPage(
            "What's it called?", page: 0, of: 3, leave: close,
            primary: FlowAction("Next", enabled: !trimmed.isEmpty) { page = 1 }
        ) {
            KitField("Greek yoghurt, oat milk", text: $name).startsTyping()
                .submitLabel(.next)
                .onSubmit { if !trimmed.isEmpty { page = 1 } }
            field("Brand", "None", $brand).padding(.top, Space.xl)
            if food == nil { RowCard { LinkRow("Read a label") { page = 3 } }.padding(.top, Space.xl) }
        }
    }

    private var basisPage: some View {
        FlowPage(
            "The figures are for", page: 1, of: 3, back: { page = 0 }, leave: close,
            primary: FlowAction("Next", enabled: basisValid) { page = 2 }
        ) {
            VStack(alignment: .leading, spacing: ChoiceRow.gap) {
                ChoiceRow("100 g", selected: basis == .per100g) { basis = .per100g }
                ChoiceRow("100 ml", selected: basis == .per100ml) { basis = .per100ml }
                ChoiceRow("One serving", selected: basis == .serving) { basis = .serving }
            }
            VStack(alignment: .leading, spacing: Space.s) {
                Text("Serving, \(unit.rawValue)").type(TypeScale.body, .muted)
                KitField(basis == .serving ? "30" : "Not known", text: $servingText)
                    #if os(iOS)
                        .keyboardType(.decimalPad)
                    #endif
                if basis == .serving {
                    HStack(spacing: ChoiceRow.gap) {
                        ChoiceRow("Grams", selected: servingUnit == .g) { servingUnit = .g }
                        ChoiceRow("Millilitres", selected: servingUnit == .ml) { servingUnit = .ml }
                    }
                }
            }
            .padding(.top, Space.xl)
            .animation(look.change(), value: basis)
            field("Pack, \(unit.rawValue)", "Not known", $packText, number: true).padding(.top, Space.xl)
        }
    }

    private var figuresPage: some View {
        FlowPage(
            "What's in it?", eyebrow: basisWords, page: 2, of: 3, back: { page = 1 }, leave: close,
            primary: FlowAction(saveTitle, enabled: canSave) { Task { await save() } }
        ) {
            VStack(alignment: .leading, spacing: Space.l) {
                ForEach(asked, id: \.0) { item in field(item.1, "Not known", binding(item.0), number: true) }
                AddButton("Add another figure") { page = 4 }
                Text("Where the figures are from").type(TypeScale.body, .muted).padding(.top, Space.m)
                Segments("Where the figures are from", [.init(false, "The label"), .init(true, "An estimate")], selected: estimate) { estimate = $0 }
            }
        }
    }

    private var asked: [(Nutrient, String)] {
        Self.shown + more.map { ($0, "\(NutrientNames.name($0)), \(NutrientNames.unit($0))") }
    }

    private var anotherPage: some View {
        FlowPage("Which figure?", back: { page = 2 }, leave: close) {
            VStack(spacing: ChoiceRow.gap) {
                ForEach(NutrientNames.order.filter { n in !asked.contains { $0.0 == n } }, id: \.self) { n in
                    ChoiceRow(NutrientNames.name(n)) {
                        more.append(n)
                        page = 2
                    }
                }
            }
        }
    }

    private func field(_ title: String, _ prompt: String, _ text: Binding<String>, number: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text(title).type(TypeScale.body, .muted)
            KitField(prompt, text: text).keyboardType(number ? .decimalPad : .default).accessibilityLabel(title)
        }
    }

    private func binding(_ n: Nutrient) -> Binding<String> {
        Binding(get: { figures[n] ?? "" }, set: { figures[n] = $0 })
    }

    // MARK: What the pages hold

    private var unit: CoachState.FoodUnit {
        switch basis {
        case .per100g: .g
        case .per100ml: .ml
        case .serving: servingUnit
        }
    }

    private var serving: Double? { Self.figure(servingText) }
    private var pack: Double? { Self.figure(packText) }

    private var basisAmount: Double? { basis == .serving ? serving : 100 }

    private var basisValid: Bool {
        let blank = servingText.trimmingCharacters(in: .whitespaces).isEmpty
        guard packText.trimmingCharacters(in: .whitespaces).isEmpty || pack.map({ $0 > 0 && $0 <= 5000 }) == true else { return false }
        if basis == .serving { return serving.map { $0 > 0 && $0 <= 2000 } == true }
        return blank || serving.map { $0 > 0 && $0 <= 5000 } == true
    }

    private var basisWords: String {
        basis == .serving ? "One serving, \(journal.number(serving ?? 0)) \(unit.rawValue)" : "Per 100 \(unit.rawValue)"
    }

    private var figuresValid: Bool {
        asked.allSatisfy { item in
            let t = (figures[item.0] ?? "").trimmingCharacters(in: .whitespaces)
            return t.isEmpty || Self.figure(t).map { $0 >= 0 } == true
        }
    }

    private var canSave: Bool { !trimmed.isEmpty && basisValid && figuresValid && !saving }

    private var saveTitle: String { food != nil ? "Save" : "Add \(trimmed)" }

    static func figure(_ text: String) -> Double? {
        Double(text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "."))
    }

    /// The figures for `basisAmount` as given.
    private var given: FoodFigures? {
        guard let amount = basisAmount else { return nil }
        var n = [String: Double]()
        for (k, _) in asked { if let v = Self.figure(figures[k] ?? "") { n[k.rawValue] = v } }
        return FoodFigures(unit: unit.rawValue, basis: amount, nutrients: n)
    }

    private func fill() {
        guard !filled else { return }
        filled = true
        guard let food else { return }
        name = food.name
        basis = food.unit == .ml ? .per100ml : .per100g
        servingUnit = food.unit
        servingText = food.serving.map { journal.number($0) } ?? ""
        packText = food.pack.map { journal.number($0) } ?? ""
        brand = food.brand ?? ""
        estimate = food.source == .estimate
        more = NutrientNames.order.filter { n in food.per100.values[n] != nil && !Self.shown.contains { $0.0 == n } }
        for (k, _) in asked { figures[k] = food.per100.values[k].map { journal.number(Self.tidy($0)) } }
    }

    /// Figures to a hundredth, as a label prints them.
    static func tidy(_ v: Double) -> Double { (v * 100).rounded() / 100 }

    private func take(_ f: LabelFields) {
        estimate = false
        if trimmed.isEmpty, let printed = f.name { name = String(printed.prefix(60)) }
        let read = f.food(name: trimmed)
        let weighed = !read.figures.unit.isEmpty
        basis = !weighed ? .serving : read.figures.basis != 100 ? .serving : read.figures.unit == "ml" ? .per100ml : .per100g
        if weighed, let unit = CoachState.FoodUnit(rawValue: read.figures.unit) { servingUnit = unit }
        servingText = read.serving.map { journal.number($0) } ?? servingText
        more = NutrientNames.order.filter { n in read.figures.nutrients[n.rawValue] != nil && !Self.shown.contains { $0.0 == n } }
        for (k, _) in asked { figures[k] = read.figures.nutrients[k.rawValue].map { journal.number(Self.tidy($0)) } }
        page = trimmed.isEmpty ? 0 : 2
    }

    private func save() async {
        guard let given else { return }
        saving = true
        defer { saving = false }
        let receipt: ActionReceipt?
        let typedBrand = brand.trimmingCharacters(in: .whitespacesAndNewlines)
        let brandSaved = typedBrand.isEmpty ? nil : String(typedBrand.prefix(40))
        let servingSaved = servingText.trimmingCharacters(in: .whitespaces).isEmpty ? nil : serving
        if let food {
            var input = FoodEdit.Input(food: food.name)
            if trimmed != food.name { input.name = trimmed }
            if Self.differ(given, from: food) { input.figures = given }
            if servingSaved != food.serving { input.serving = servingSaved.map { .set($0) } ?? .clear }
            if pack != food.pack { input.pack = pack.map { .set($0) } ?? .clear }
            if brandSaved != food.brand { input.brand = brandSaved.map { .set($0) } ?? .clear }
            input.source = estimate ? "estimate" : "label"
            receipt = await journal.run(FoodEdit.self, input, confirmed: true)
        } else {
            receipt = await journal.run(
                FoodSave.self, .init(name: trimmed, brand: brandSaved, figures: given, serving: servingSaved, pack: pack, source: estimate ? "estimate" : "label"),
                confirmed: true)
        }
        if receipt?.outcome == .applied { navigator.endFlow() }
    }

    /// Whether `given` says anything other than what `food` holds, to the hundredth shown.
    static func differ(_ given: FoodFigures, from food: CoachState.Food) -> Bool {
        if given.unit != food.unit.rawValue { return true }
        let per100 = given.nutrients.mapValues { tidy($0 * 100 / given.basis) }
        let stored = Dictionary(uniqueKeysWithValues: food.per100.values.map { ($0.key.rawValue, tidy($0.value)) })
        return per100 != stored
    }
}
