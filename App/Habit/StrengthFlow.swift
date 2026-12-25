import Actions
import Engine
import Kit
import Store
import SwiftUI

/// What makes a habit's servings strong.
enum StrengthKind: Hashable {
    case alcohol, caffeine

    init(_ strength: StrengthInput) { self = strength.unit == StrengthUnit.mg.rawValue ? .caffeine : .alcohol }

    init?(_ category: HabitCategory) {
        switch category {
        case .alcohol: self = .alcohol
        case .caffeine: self = .caffeine
        default: return nil
        }
    }

    /// Nil when the name says neither, or both. An energy drink is caffeine.
    init?(name: String) {
        let caffeine = Self.says(name, Self.caffeine.words)
        if Self.says(name, Self.alcohol.words.filter { !caffeine || $0 != "drink" }) {
            if caffeine { return nil }
            self = .alcohol
        } else if caffeine {
            self = .caffeine
        } else {
            return nil
        }
    }

    /// From the start of a word, so "cola" is not in Chocolate.
    static func says(_ name: String, _ words: [String]) -> Bool {
        name.lowercased().split { !$0.isLetter }.contains { part in words.contains { part.hasPrefix($0) } }
    }

    static let spirits = ["gin", "vodka", "whisk", "rum", "tequila", "brandy", "spirit"]
    static let wines = ["wine", "prosecco", "champagne"]
    static let beers = ["beer", "cider", "lager", "ale"]

    var words: [String] {
        switch self {
        case .alcohol: Self.spirits + Self.wines + Self.beers + ["drink", "alcohol", "booze"]
        case .caffeine: ["coffee", "tea", "caffeine", "energy", "cola", "espresso"]
        }
    }
}

extension StrengthInput {
    /// A drink of this size, counted as `kept` counts one: its unit, and the grams in its standard drink. UK units
    /// where nothing says otherwise.
    static func drink(abv: Double?, servingMl: Double, like kept: StrengthInput?) -> StrengthInput {
        guard let kept, StrengthKind(kept) == .alcohol else {
            return StrengthInput(unit: StrengthUnit.ukUnit.rawValue, servingMl: servingMl, abv: abv)
        }
        return StrengthInput(unit: kept.unit, servingMl: servingMl, abv: abv, drinkGrams: kept.drinkGrams)
    }

    /// One serving in the unit it is counted in.
    var perServing: Double? {
        StrengthUnit(rawValue: unit).flatMap {
            FigureStrength(unit: $0, servingMl: servingMl, abv: abv, drinkGrams: drinkGrams, caffeineMg: caffeineMg).perServing()
        }
    }

    /// `count` servings of a drink as a figure and its words: "2.4" "units", "19" "g of alcohol".
    func comesTo(_ count: Double = 1) -> (value: Double, words: String)? {
        guard StrengthKind(self) == .alcohol, let one = perServing else { return nil }
        let tenths = (count * one * 10).rounded() / 10
        return switch StrengthUnit(rawValue: unit) {
        case .grams: ((count * one).rounded(), "g of alcohol")
        case .standardDrink: (tenths, tenths == 1 ? "standard drink" : "standard drinks")
        default: (tenths, tenths == 1 ? "unit" : "units")
        }
    }
}

extension JournalModel {
    /// How this habit's drinks are counted, else how the person's other drinks are, so they add up together.
    func drinkCount(for habitID: String?) -> StrengthInput? {
        let own = habitID.flatMap { habit($0) }
        return ([own].compactMap { $0 } + habits).lazy.compactMap(\.strength).first { $0.unit != .mg }.map(StrengthInput.init)
    }

    /// "13.5%", "95 mg caffeine".
    func strengthFigure(abv: Double?, caffeineMg: Double?) -> String? {
        abv.map { "\(number($0))%" } ?? caffeineMg.map { "\(number($0)) mg caffeine" }
    }
}

/// What the strength pages hand back.
struct StrengthAnswer: Equatable {
    /// Nil for none; for an entry, nil leaves it to the habit's.
    var strength: StrengthInput?
    /// The drink's name, while the figure is still the one its label gave.
    var name: String?
}

/// How strong one serving of a habit is, or one entry of it: the figure, a drink's size, and the label reader as the
/// other way to fill them.
struct StrengthFlow: View {
    enum Step: Hashable { case kind, strength, size, label }

    /// `.habitStrength` or `.amount`: whose strength it is, and where a label's figures belong.
    let target: LabelTarget
    let name: String
    /// "glass": one of what is counted; nil where the unit is no thing, such as a time or an hour.
    let one: String?
    let category: HabitCategory
    /// What is set: the habit's, or the entry's own.
    let set: StrengthInput?
    /// The habit's, for an entry of it.
    let usual: StrengthInput?
    let saving: Bool
    let back: () -> Void
    let done: (StrengthAnswer) -> Void

    @State private var step: Step
    @State private var kind: StrengthKind?
    /// The question of which kind came first, so Back returns to it.
    @State private var asked: Bool
    @State private var abv: Double
    @State private var mg: Double
    /// Nil until a size is set or picked.
    @State private var ml: Double?
    @State private var sizing: Double
    @State private var read: LabelResult?
    /// A size of the person's own, offered in place of the listed one nearest it.
    @State private var own: Double?
    private let sizes: [Double]
    private let usualMl: Double
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    /// `step` is for renders of the later pages.
    init(
        target: LabelTarget, name: String, one: String?, category: HabitCategory = .other, set: StrengthInput?,
        usual: StrengthInput? = nil, saving: Bool = false, step: Step? = nil, back: @escaping () -> Void,
        done: @escaping (StrengthAnswer) -> Void
    ) {
        self.target = target
        self.name = name
        self.one = one
        self.category = category
        self.set = set
        self.usual = usual
        self.saving = saving
        self.back = back
        self.done = done
        let from = set ?? usual
        let start = Start(word: one, name: name, abv: from?.abv)
        sizes = start.sizes
        usualMl = start.ml
        let kind = from.map(StrengthKind.init) ?? StrengthKind(category) ?? StrengthKind(name: name)
        _kind = State(initialValue: kind)
        _asked = State(initialValue: kind == nil)
        _step = State(initialValue: step ?? (kind == nil ? .kind : .strength))
        _abv = State(initialValue: start.abv)
        _mg = State(initialValue: from?.caffeineMg ?? start.mg)
        _ml = State(initialValue: from?.servingMl)
        _own = State(initialValue: from?.servingMl.flatMap { start.sizes.contains($0) ? nil : $0 })
        _sizing = State(initialValue: from?.servingMl ?? start.ml)
    }

    private var isEntry: Bool { if case .amount = target { true } else { false } }
    private var habitID: String? {
        switch target {
        case .habitStrength(let id): id
        case .amount(let id, _): id
        default: nil
        }
    }
    private var leave: FlowAction { FlowAction("Close") { navigator.endFlow() } }
    /// "a glass", "an espresso", "each one".
    private var aOne: String {
        guard let one, let first = one.lowercased().first else { return "each one" }
        return "\("aeiou".contains(first) ? "an" : "a") \(one)"
    }

    var body: some View {
        FlowSteps(step) { step in
            switch step {
            case .kind: kindPage
            case .strength: strengthPage
            case .size: sizePage
            case .label:
                LabelFlow(target: target, serving: ml, back: { self.step = .strength }, done: take)
            }
        }
    }

    // MARK: Pages

    private var kindPage: some View {
        FlowPage(
            "What's in \(aOne)?", page: 0, of: asked ? 2 : 1, back: asked ? back : { step = .strength }, leave: leave
        ) {
            VStack(spacing: ChoiceRow.gap) {
                ChoiceRow("Alcohol", selected: kind == .alcohol) { pick(.alcohol) }
                ChoiceRow("Caffeine", selected: kind == .caffeine) { pick(.caffeine) }
            }
        }
    }

    private var strengthPage: some View {
        FlowPage(
            isEntry ? "How strong this time?" : "How strong is \(aOne)?", page: 1, of: asked ? 2 : 1,
            back: asked ? { step = .kind } : back, leave: leave,
            primary: FlowAction(savesNow ? "Save" : "Done", enabled: !saving, action: finish), secondary: none
        ) {
            VStack(alignment: .leading, spacing: Space.xxl) {
                if kind == .caffeine {
                    AmountStepper(
                        value: hundredths($mg), unit: caffeineWords, in: min(1, mg)...Limits.maxCaffeineMg, step: 5,
                        text: { journal.number($0) })
                } else {
                    AmountStepper(
                        value: hundredths($abv), unit: "alcohol", in: min(0.1, abv)...Limits.maxAbv, step: 0.1,
                        text: { "\(journal.number($0))%" })
                    if !isEntry { size }
                }
                VStack(spacing: 0) {
                    if !settled, !asked {
                        LinkRow("What's in it", value: kind == .caffeine ? "Caffeine" : "Alcohol") { step = .kind }
                    }
                    LinkRow("Read a label") { step = .label }
                }
            }
        }
    }

    /// The size of one, and what one comes to in the unit the habit is counted in.
    private var size: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            WordFlow(spacing: Space.xs) {
                ForEach(sizeChoices, id: \.self) { choice in
                    WordChip("\(journal.number(choice)) ml", selected: choice == shownMl, tight: true) { ml = choice }
                }
                WordChip("Other", selected: false, says: "Another size", tight: true) {
                    sizing = shownMl
                    step = .size
                }
            }
            .changes(on: shownMl)
            if let (value, words) = answer?.comesTo() {
                Text("\(journal.number(value)) \(words)").type(TypeScale.bodyL, .muted).contentTransition(.numericText())
            }
        }
    }

    private var sizePage: some View {
        FlowPage(
            "How big is \(aOne)?", back: { step = .strength }, leave: leave,
            primary: FlowAction("Done") {
                pick(size: sizing)
                step = .strength
            }
        ) {
            AmountStepper(
                value: hundredths($sizing), unit: "ml", in: min(1, sizing)...Limits.maxServingMl, step: 5,
                text: { journal.number($0) })
        }
    }

    // MARK: Words and choices

    /// An entry can be of several, and its figure is for one: "mg caffeine a cup".
    private var caffeineWords: String { isEntry ? "mg caffeine \(one == nil ? "each" : aOne)" : "mg caffeine" }
    private var savesNow: Bool { !isEntry && habitID != nil }
    private var shownMl: Double { ml ?? usualMl }
    private var sizeChoices: [Double] {
        guard let own, let near = sizes.min(by: { abs($0 - own) < abs($1 - own) }) else { return sizes }
        return (sizes.filter { $0 != near } + [own]).sorted()
    }

    /// Whether alcohol or caffeine is already known, and not only guessed from the name.
    private var settled: Bool { self.set != nil || usual != nil || StrengthKind(category) != nil }

    private var none: FlowAction? {
        guard set != nil else { return nil }
        let figure = usual.flatMap { journal.strengthFigure(abv: $0.abv, caffeineMg: $0.caffeineMg) }
        return FlowAction(figure.map { "The usual \($0)" } ?? "No strength", enabled: !saving) { done(StrengthAnswer()) }
    }

    // MARK: Changes

    /// Finer than any label prints.
    private func hundredths(_ value: Binding<Double>) -> Binding<Double> {
        Binding(get: { value.wrappedValue }, set: { value.wrappedValue = max(($0 * 100).rounded() / 100, 0.01) })
    }

    private func pick(_ choice: StrengthKind) {
        kind = choice
        step = .strength
    }

    private func pick(size: Double) {
        ml = size
        if !sizes.contains(size) { own = size }
    }

    private func take(_ result: LabelResult) {
        if let read = result.fields.abv {
            kind = .alcohol
            abv = read
            if let size = result.servingMl, !isEntry { pick(size: size) }
        } else if let read = result.fields.caffeineMg {
            kind = .caffeine
            mg = read
        }
        read = result
        step = .strength
    }

    /// What the page says, in the unit already counted in.
    private var answer: StrengthInput? {
        switch kind {
        case .caffeine: StrengthInput(unit: StrengthUnit.mg.rawValue, caffeineMg: mg)
        case .alcohol:
            isEntry
                ? StrengthInput(unit: StrengthUnit.ukUnit.rawValue, abv: abv)
                : .drink(abv: abv, servingMl: shownMl, like: journal.drinkCount(for: habitID))
        case nil: nil
        }
    }

    private func finish() {
        guard let answer else { return }
        // Nothing moved: an entry goes on following its habit, and nothing is written.
        let from = set ?? usual
        let same = isEntry ? answer.abv == from?.abv && answer.caffeineMg == from?.caffeineMg : answer == from
        let label = read.flatMap { kind == .caffeine ? $0.fields.caffeineMg == mg : $0.fields.abv == abv } == true
        if same, !label || !isEntry { return back() }
        done(StrengthAnswer(strength: answer, name: label ? read?.fields.name : nil))
    }

    /// Where the pages start with nothing set, and the sizes offered, from what is counted and what it is called.
    private struct Start {
        let abv: Double
        let ml: Double
        let mg: Double
        let sizes: [Double]

        init(word: String?, name: String, abv set: Double?) {
            let word = word?.lowercased() ?? ""
            func called(_ words: [String]) -> Bool { StrengthKind.says(name, words) }
            let shot = ["shot", "measure", "single", "double"].contains(word)
            let known: Double? =
                called(StrengthKind.spirits) || shot ? 40
                : called(StrengthKind.beers) || ["pint", "half", "can"].contains(word) ? 4.5
                : called(StrengthKind.wines) || word == "glass" ? 13 : nil
            abv = set ?? known ?? 5
            switch word {
            case "pint": (ml, sizes) = (568, [284, 568])
            case "half": (ml, sizes) = (284, [284, 568])
            case "can": (ml, sizes) = (440, [330, 440, 500])
            case "bottle": (ml, sizes) = abv >= 8 ? (750, [187, 375, 750]) : (330, [275, 330, 500])
            case "double": (ml, sizes) = (50, [25, 35, 50])
            default:
                switch set ?? known {
                case nil: (ml, sizes) = (330, [175, 330, 568])
                case let strong? where strong >= 20: (ml, sizes) = (25, [25, 35, 50])
                case let strong? where strong >= 8: (ml, sizes) = (175, [125, 175, 250])
                default: (ml, sizes) = (440, [330, 440, 568])
                }
            }
            mg =
                called(["tea"]) ? 45 : called(["cola"]) ? 35 : called(["energy"]) ? 80
                : ["espresso", "shot"].contains(word) || called(["espresso"]) ? 65 : 95
        }
    }
}
