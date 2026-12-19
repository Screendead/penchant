import Actions
import Kit
import Store
import SwiftUI

/// A habit's name and unit: a new habit when `habitID` is nil.
struct HabitEditFlow: View {
    let habitID: String?
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look

    @State private var page: Int
    @State private var name = ""
    @State private var unit: UnitChoice?
    @State private var ownPlural = ""
    @State private var ownSingular = ""
    @State private var filled = false
    @State private var saving = false

    /// `page` is for renders of the second page.
    init(habitID: String?, page: Int = 0) {
        self.habitID = habitID
        _page = State(initialValue: page)
    }

    private var habit: Habit? { habitID.flatMap { journal.habit($0) } }
    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        ZStack {
            if page == 0 { namePage } else { unitPage }
        }
        .animation(look.change(), value: page)
        .onAppear(perform: fill)
    }

    private var namePage: some View {
        FlowPage(
            "What's it called?", page: 0, of: 2,
            leave: FlowAction("Close") { navigator.endFlow() },
            primary: FlowAction("Next", enabled: !trimmed.isEmpty) { page = 1 }
        ) {
            KitField("Coffee, gum, wine", text: $name)
                .submitLabel(.next)
                .onSubmit { if !trimmed.isEmpty { page = 1 } }
        }
        .transition(look.transition(.move(edge: .leading)))
    }

    private var unitPage: some View {
        FlowPage(
            "What do you count?", page: 1, of: 2,
            back: { page = 0 },
            leave: FlowAction("Close") { navigator.endFlow() },
            primary: FlowAction(saveTitle, enabled: canSave) {
                Task { await save() }
            }
        ) {
            VStack(alignment: .leading, spacing: ChoiceRow.gap) {
                ForEach(UnitChoice.all) { choice in
                    ChoiceRow(choice.title, selected: unit == choice) { unit = choice }
                }
                if unit == .own {
                    VStack(alignment: .leading, spacing: Space.s) {
                        KitField("Several: sticks", text: $ownPlural)
                        KitField("One: stick", text: $ownSingular)
                    }
                    .padding(.top, Space.s)
                    .transition(look.transition(.opacity))
                }
            }
            .animation(look.change(), value: unit)
        }
        .transition(look.transition(.move(edge: .trailing)))
    }

    private var saveTitle: String { habitID != nil ? "Save" : trimmed.isEmpty ? "Add" : "Add \(trimmed)" }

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

    private func save() async {
        guard let stored else { return }
        saving = true
        defer { saving = false }
        let receipt: ActionReceipt?
        if let habit {
            var input = HabitEdit.Input(habitId: habit.id)
            if trimmed != habit.name { input.name = trimmed }
            if stored.unit != habit.unit { input.unit = stored.unit.rawValue }
            if stored.plural != habit.unitLabel { input.unitLabel = stored.plural.map { .set($0) } ?? .clear }
            if stored.singular != habit.unitSingular {
                input.unitSingular = stored.singular.map { .set($0) } ?? .clear
            }
            receipt = await journal.run(HabitEdit.self, input, confirmed: true)
        } else {
            receipt = await journal.run(
                HabitCreate.self,
                .init(
                    name: trimmed, unit: stored.unit.rawValue, unitLabel: stored.plural, unitSingular: stored.singular),
                confirmed: true)
        }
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
