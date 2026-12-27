import Actions
import Engine
import Kit
import Store
import SwiftUI

/// The dumbbells or kettlebells owned: adjustable, handles with plates, or fixed weights, with common ones to pick and every
/// load they make listed.
struct LoadsFlow: View {
    let profile: TrainingProfile
    let back: () -> Void
    @Environment(JournalModel.self) private var journal

    enum Implement: String, CaseIterable, Hashable {
        case db, kb
        var words: String { self == .db ? "Dumbbells" : "Kettlebells" }
    }
    private enum Step: Hashable { case which, mode(Implement), edit(Implement) }

    @State private var step = Step.which
    @State private var draft = LoadsDraft()
    @State private var saving = false

    private var pounds: Bool { profile.liftsInPounds }
    private var close: FlowAction { FlowAction("Cancel", action: back) }

    var body: some View {
        FlowSteps(step) { step in
            switch step {
            case .which:
                FlowPage("Loads", back: back) {
                    VStack(spacing: ChoiceRow.gap) {
                        ForEach(Implement.allCases, id: \.self) { i in
                            ChoiceRow(i.words, detail: summary(i)) { open(i) }
                        }
                    }
                }
            case .mode(let i):
                FlowPage("How do your \(i.words.lowercased()) change weight?", back: { self.step = .which }, leave: close) {
                    VStack(spacing: ChoiceRow.gap) {
                        ForEach(LoadsDraft.Mode.allCases, id: \.self) { mode in
                            ChoiceRow(mode.rawValue, selected: draft.mode == mode) {
                                draft.mode = mode
                                self.step = .edit(i)
                            }
                        }
                        if profile.kit?[i.rawValue] != nil { ChoiceRow("I have none", quiet: true) { save(i, nil) } }
                    }
                }
            case .edit(let i): editor(i)
            }
        }
    }

    private func open(_ i: Implement) {
        draft = LoadsDraft(profile.kit?[i.rawValue]?.object, pounds: pounds, pair: i == .db)
        step = .mode(i)
    }

    private func summary(_ i: Implement) -> String {
        guard let loads = kitLoads(profile.kit)[i == .db ? .db : .kb], let first = loads.first, let last = loads.last else { return "Not set" }
        let words = { SessionWords.loadNumber($0, pounds: pounds) }
        return first == last ? SessionWords.load(first, pounds: pounds) : "\(loads.count) loads, \(words(first)) to \(words(last)) \(pounds ? "lb" : "kg")"
    }

    private func editor(_ i: Implement) -> some View {
        let unit = pounds ? "lb" : "kg", loads = draft.loads(pounds: pounds, together: 1)
        return FlowPage(
            i.words, eyebrow: draft.mode?.rawValue, back: { step = .mode(i) }, leave: close,
            primary: FlowAction("Save", enabled: !loads.isEmpty && !saving) { save(i, draft.rack(pounds: pounds)) }
        ) {
            VStack(alignment: .leading, spacing: Space.xl) {
                switch draft.mode ?? .fixed {
                case .adjustable:
                    VStack(spacing: ChoiceRow.gap) {
                        ForEach(LoadsDraft.presets(pounds), id: \.0) { name, from, to, by in
                            ChoiceRow(name, selected: draft.from == from && draft.to == to && draft.by == by) { (draft.from, draft.to, draft.by) = (from, to, by) }
                        }
                    }
                    figure("Lightest", $draft.from, unit, 0.5...100, 0.5)
                    figure("Heaviest", $draft.to, unit, 1...(pounds ? 440 : 200), draft.by)
                    figure("Each step", $draft.by, unit, 0.5...(pounds ? 10 : 5), 0.5)
                case .plates:
                    figure("One handle, empty", $draft.handle, unit, 0...(pounds ? 30 : 12), 0.5)
                    VStack(alignment: .leading, spacing: Space.s) {
                        GroupLabel("Plates, how many of each")
                        ForEach(LoadsDraft.plateSizes(pounds, and: draft.plates), id: \.self) { size in
                            let count = draft.plates[size] ?? 0
                            HStack {
                                Text("\(words(size)) \(unit)").type(TypeScale.rowTitle).frame(maxWidth: .infinity, alignment: .leading)
                                GlyphButton(says: "Fewer \(words(size)) \(unit) plates") { draft.plates[size] = max(0, (draft.plates[size] ?? 0) - 2) } mark: { Text("−").type(TypeScale.displayM) }.disabled(count == 0)
                                Text("\(count)").type(TypeScale.monoL).frame(width: 44)
                                GlyphButton(says: "More \(words(size)) \(unit) plates") { draft.plates[size] = min(40, (draft.plates[size] ?? 0) + 2) } mark: { Text("+").type(TypeScale.displayM) }
                            }
                            .accessibilityElement(children: .contain)
                        }
                    }
                case .fixed:
                    WordFlow(spacing: Space.xs) {
                        ForEach(LoadsDraft.weights(i == .kb, pounds, and: draft.weights), id: \.self) { w in
                            PickChip(words: words(w), on: draft.weights.contains(w)) {
                                if draft.weights.contains(w) { draft.weights.remove(w) } else { draft.weights.insert(w) }
                            }
                        }
                    }
                    HStack(spacing: Space.s) {
                        KitField("Another, \(unit)", text: $draft.typed).keyboardType(.decimalPad)
                        QuietButton("Add", ink: .text) {
                            if let w = Double(draft.typed.replacing(",", with: ".")), w > 0, w <= (pounds ? 440 : 200) { draft.weights.insert(w) }
                            draft.typed = ""
                        }
                    }
                }
                SwitchRow("Two of them", on: $draft.pair)
                if !loads.isEmpty {
                    VStack(alignment: .leading, spacing: Space.xs) {
                        GroupLabel(loads.count == 1 ? "1 load" : "\(loads.count) loads")
                        Text(loads.map { SessionWords.loadNumber($0, pounds: pounds) }.joined(separator: ", ") + " \(unit)").type(TypeScale.monoM)
                    }
                    if draft.pair, draft.mode == .plates {
                        let both = draft.loads(pounds: pounds, together: 2)
                        VStack(alignment: .leading, spacing: Space.xs) {
                            GroupLabel("Both at once")
                            Text(both.map { SessionWords.loadNumber($0, pounds: pounds) }.joined(separator: ", ") + " \(unit)").type(TypeScale.monoM)
                        }
                    }
                }
            }
        }
    }

    private func words(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(0...2))) }

    private func figure(_ title: String, _ value: Binding<Double>, _ unit: String, _ range: ClosedRange<Double>, _ step: Double) -> some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            GroupLabel(title)
            AmountStepper(value: value, unit: unit, in: range, step: step, compact: true, text: words)
        }
    }

    private func save(_ i: Implement, _ rack: TrainingSaveRack.Rack?) {
        saving = true
        Task {
            let done = await journal.run(TrainingSaveRack.self, .init(implement: i.rawValue, rack: rack))?.outcome == .applied
            saving = false
            if done { step = .which }
        }
    }
}

/// One implement's loads as the person sets them, in the unit they lift in.
struct LoadsDraft {
    enum Mode: String, CaseIterable {
        case adjustable = "Adjustable"
        case plates = "Handles with plates"
        case fixed = "Fixed weights"
    }

    var mode: Mode?
    var from = 2.5, to = 25.0, by = 2.5
    var handle = 2.0
    var plates: [Double: Int] = [:]
    var weights: Set<Double> = []
    var pair = true
    var typed = ""

    init() {}

    init(_ rack: JSONObject?, pounds: Bool, pair: Bool) {
        self.pair = rack.map { $0["n"]?.number == 2 } ?? pair
        if pounds { (from, to, by, handle) = (5, 50, 5, 5) }
        guard let rack else { return }
        let shown = { (kg: Double) in pounds ? (kg / kgPerPound * 4).rounded() / 4 : kg }
        if rack["t"]?.string == "plates" {
            mode = .plates
            handle = shown(rack["h"]?.number ?? 0)
            for p in rack["p"]?.array?.compactMap(\.array) ?? [] where p.count == 2 {
                if let kg = p[0].number, let n = p[1].number { plates[shown(kg)] = Int(n) }
            }
        } else if let r = rack["r"]?.array?.compactMap(\.number), r.count == 3 {
            mode = .adjustable
            (from, to, by) = (shown(r[0]), shown(r[1]), shown(r[2]))
        } else {
            mode = .fixed
            weights = Set((rack["w"]?.array ?? []).compactMap(\.number).map(shown))
        }
    }

    func rack(pounds: Bool) -> TrainingSaveRack.Rack? {
        let kg = { (v: Double) in ((pounds ? v * kgPerPound : v) * 100).rounded() / 100 }
        let count: Int64 = pair ? 2 : 1
        switch mode {
        case .adjustable?:
            guard by > 0, to >= from else { return nil }
            let settings = stride(from: from, through: to + 0.001, by: by).prefix(40).map(kg)
            return .init(count: count, weights: settings, range: [kg(from), settings.last ?? kg(from), kg(by)])
        case .plates?:
            return .init(
                count: count, handle: kg(handle),
                plates: plates.filter { $0.value > 0 }.sorted { $0.key < $1.key }.map { .init(kg: kg($0.key), count: Int64($0.value)) })
        case .fixed?: return weights.isEmpty ? nil : .init(count: count, weights: weights.sorted().prefix(40).map(kg))
        case nil: return nil
        }
    }

    func loads(pounds: Bool, together: Int) -> [Double] {
        guard let rack = rack(pounds: pounds)?.json else { return [] }
        return kitLoads(JSONObject(["db": .object(rack)]))[together == 2 ? .db2 : .db] ?? []
    }

    static func presets(_ pounds: Bool) -> [(String, Double, Double, Double)] {
        pounds
            ? [("5 to 25 lb in 2.5s", 5, 25, 2.5), ("5 to 50 lb in 5s", 5, 50, 5), ("10 to 90 lb in 5s", 10, 90, 5)]
            : [("2 to 24 kg in 2s", 2, 24, 2), ("2.5 to 25 kg in 2.5s", 2.5, 25, 2.5), ("5 to 40 kg in 2.5s", 5, 40, 2.5)]
    }

    static func plateSizes(_ pounds: Bool, and had: [Double: Int]) -> [Double] {
        Set(pounds ? [1.25, 2.5, 5, 10, 15, 25, 35, 45] : [0.5, 1, 1.25, 1.5, 2, 2.5, 5, 7.5, 10, 15, 20]).union(had.keys).sorted()
    }

    static func weights(_ kettlebells: Bool, _ pounds: Bool, and had: Set<Double>) -> [Double] {
        let common: [Double] =
            switch (kettlebells, pounds) {
            case (true, false): [4, 6, 8, 10, 12, 14, 16, 18, 20, 24, 28, 32, 36, 40, 48]
            case (true, true): [10, 15, 20, 25, 30, 35, 40, 45, 50, 55, 60, 70, 80, 90]
            case (false, false):
                [1, 2, 2.5, 3, 4, 5, 6, 7, 7.5, 8, 9, 10, 12, 12.5, 14, 15, 16, 17.5, 18, 20, 22.5, 24, 25, 27.5, 30, 32.5, 35, 40]
            case (false, true): [3, 5, 8, 10, 12, 15, 17.5, 20, 22.5, 25, 30, 35, 40, 45, 50, 52.5, 55, 60, 70, 80, 90, 100]
            }
        return Set(common).union(had).sorted()
    }
}
