import Actions
import Engine
import Kit
import Store
import SwiftUI

/// Saved foods, the most recently used first; each opens its edit flow.
struct FoodsScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        let foods = Array(journal.coachState.foods.reversed())
        Page(
            "Food", back: { navigator.back() },
            trailing: { if !foods.isEmpty { FoodAddButton("Add a food") { navigator.start(.foodEdit(id: nil)) } } }
        ) {
            Text("Saved foods").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            if foods.isEmpty {
                PrimaryButton("Add a food") { navigator.start(.foodEdit(id: nil)) }.padding(.top, Space.xl)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(foods, id: \.name) { food in
                        LinkRow(food.name, value: FoodWords.summary(food, journal)) {
                            navigator.start(.foodEdit(id: food.name))
                        }
                    }
                }
                .padding(.top, Space.xl)
                .changes(on: foods.map(\.name))
            }
        }
    }
}

/// How a saved food reads, over two lines: "~120 kcal · ~4 g protein", then "per 30 g". "~" marks an estimate.
enum FoodWords {
    @MainActor static func summary(_ food: CoachState.Food, _ journal: JournalModel) -> String? {
        let shown = food.nutrientsFor(1, .serving) ?? food.per100
        let mark = food.source == .estimate ? "~" : ""
        let parts = [
            shown.values[.kcal].map { "\(mark)\(journal.number($0.rounded()))\u{a0}kcal" },
            shown.values[.proteinG].map { "\(mark)\(journal.number(($0 * 10).rounded() / 10))\u{a0}g\u{a0}protein" },
        ].compactMap { $0 }
        guard !parts.isEmpty else { return nil }
        let per = food.weightless ? "per serving" : "per \(journal.number(food.serving ?? 100)) \(food.unit.rawValue)"
        return parts.joined(separator: " · ") + "\n" + per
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
    @State private var servingUnit: CoachState.FoodUnit = .g
    @State private var figures: [Nutrient: String] = [:]
    @State private var fromLabel = false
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
            VStack(alignment: .leading, spacing: 0) {
                if food == nil {
                    LinkRow("Read a label") { page = 3 }
                } else if let food {
                    LinkRow("Delete this food", ink: .muted, chevron: false) { Task { await delete(food) } }
                }
            }
            .padding(.top, Space.xl)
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
        }
    }

    private var figuresPage: some View {
        FlowPage(
            "What's in it?", eyebrow: basisWords, page: 2, of: 3, back: { page = 1 }, leave: close,
            primary: FlowAction(saveTitle, enabled: canSave) { Task { await save() } }
        ) {
            VStack(alignment: .leading, spacing: Space.l) {
                ForEach(Self.shown, id: \.0) { item in
                    VStack(alignment: .leading, spacing: Space.s) {
                        Text(item.1).type(TypeScale.body, .muted)
                        KitField("Not known", text: binding(item.0))
                            #if os(iOS)
                                .keyboardType(.decimalPad)
                            #endif
                    }
                }
            }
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

    private var basisAmount: Double? { basis == .serving ? serving : 100 }

    private var basisValid: Bool {
        let blank = servingText.trimmingCharacters(in: .whitespaces).isEmpty
        if basis == .serving { return serving.map { $0 > 0 && $0 <= 2000 } == true }
        return blank || serving.map { $0 > 0 && $0 <= 5000 } == true
    }

    private var basisWords: String {
        basis == .serving ? "One serving, \(journal.number(serving ?? 0)) \(unit.rawValue)" : "Per 100 \(unit.rawValue)"
    }

    private var figuresValid: Bool {
        Self.shown.allSatisfy { item in
            let t = (figures[item.0] ?? "").trimmingCharacters(in: .whitespaces)
            return t.isEmpty || Self.figure(t).map { $0 >= 0 } == true
        }
    }

    private var canSave: Bool { !trimmed.isEmpty && basisValid && figuresValid && !saving }

    private var saveTitle: String { food != nil ? "Save" : "Add \(trimmed)" }

    static func figure(_ text: String) -> Double? {
        Double(text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "."))
    }

    /// The figures for `basisAmount` as given, with any the page does not ask for carried over from the food.
    private var given: FoodFigures? {
        guard let amount = basisAmount else { return nil }
        var n = [String: Double]()
        if let food {
            for (k, v) in food.per100.values where !Self.shown.contains(where: { $0.0 == k }) {
                n[k.rawValue] = v * amount / 100
            }
        }
        for (k, _) in Self.shown { if let v = Self.figure(figures[k] ?? "") { n[k.rawValue] = v } }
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
        for (k, _) in Self.shown { figures[k] = food.per100.values[k].map { journal.number(Self.tidy($0)) } }
    }

    /// Figures to a hundredth, as a label prints them.
    static func tidy(_ v: Double) -> Double { (v * 100).rounded() / 100 }

    /// A label's read: per 100 when the panel gave it, else per serving.
    private func take(_ f: LabelFields) {
        fromLabel = true
        if trimmed.isEmpty, let printed = f.name { name = String(printed.prefix(60)) }
        let ml = f.volumeMl != nil
        var values: [String: Double]
        if let whole = f.whole {
            // The can is what they will log one of.
            basis = .per100ml
            values = whole.nutrients.mapValues { $0 * 100 / whole.ml }
            servingText = journal.number(whole.ml)
        } else if !f.per100.isEmpty {
            basis = ml ? .per100ml : .per100g
            values = f.per100
            servingText = f.servingAmount.map { journal.number($0) } ?? servingText
        } else {
            basis = .serving
            servingUnit = ml ? .ml : .g
            values = f.perServing
            servingText = f.servingAmount.map { journal.number($0) } ?? ""
            values[Nutrient.caffeineMg.rawValue] = values[Nutrient.caffeineMg.rawValue] ?? f.caffeineMg
        }
        for (k, _) in Self.shown { figures[k] = values[k.rawValue].map { journal.number(Self.tidy($0)) } }
        page = trimmed.isEmpty ? 0 : 2
    }

    private func save() async {
        guard let given else { return }
        saving = true
        defer { saving = false }
        let receipt: ActionReceipt?
        let servingSaved = servingText.trimmingCharacters(in: .whitespaces).isEmpty ? nil : serving
        if let food {
            var input = FoodEdit.Input(food: food.name)
            if trimmed != food.name { input.name = trimmed }
            if Self.differ(given, from: food) { input.figures = given }
            if servingSaved != food.serving { input.serving = servingSaved.map { .set($0) } ?? .clear }
            receipt = await journal.run(FoodEdit.self, input, confirmed: true)
        } else {
            receipt = await journal.run(
                FoodSave.self, .init(name: trimmed, figures: given, serving: servingSaved, source: fromLabel ? "label" : nil),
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

    private func delete(_ food: CoachState.Food) async {
        let receipt = await journal.run(FoodDelete.self, .init(food: food.name), confirmed: true)
        if receipt?.outcome == .applied { navigator.endFlow() }
    }
}
