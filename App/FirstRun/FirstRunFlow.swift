import Actions
import Kit
import Store
import SwiftUI

/// "What do you want to track?", "Add your habits", "You're all set!". Start ends it with
/// `AppModel.finishFirstRun(areas:)`.
struct FirstRunFlow: View {
    @Environment(AppModel.self) private var app
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look

    @State private var page: Int
    @State private var areas: Set<TrackArea>
    @State private var picked: Set<HabitPreset>
    @State private var saving = false

    private static let pages = 3

    init(page: Int = 0, areas: Set<TrackArea> = Set(TrackArea.allCases), picked: Set<HabitPreset> = []) {
        _page = State(initialValue: page)
        _areas = State(initialValue: areas)
        _picked = State(initialValue: picked)
    }

    var body: some View {
        ZStack {
            switch page {
            case 0: track.transition(look.transition(.push(from: .trailing)))
            case 1: habits.transition(look.transition(.push(from: .trailing)))
            default: done.transition(look.transition(.push(from: .trailing)))
            }
        }
    }

    private func go(_ next: Int) { withAnimation(look.change()) { page = next } }

    private var leave: FlowAction { FlowAction("Close") { app.finishFirstRun() } }

    // MARK: Pages

    private var track: some View {
        FlowPage(
            "What do you want to track?", page: 0, of: Self.pages, leave: leave,
            primary: FlowAction("Continue", enabled: !areas.isEmpty) { go(areas.contains(.habits) ? 1 : 2) }
        ) {
            VStack(spacing: ChoiceRow.gap) {
                ForEach(TrackArea.allCases, id: \.self) { area in
                    ChoiceRow(area.name, selected: areas.contains(area)) { areas.toggle(area) }
                }
            }
        }
    }

    private var habits: some View {
        FlowPage(
            "Add your habits", page: 1, of: Self.pages, back: { go(0) }, leave: leave,
            primary: FlowAction("Continue") { go(2) }
        ) {
            VStack(spacing: ChoiceRow.gap) {
                ForEach(HabitPreset.all) { preset in
                    if made(preset.name) {
                        ChoiceRow(preset.name, selected: true) {}
                    } else {
                        ChoiceRow(preset.name, selected: picked.contains(preset)) { picked.toggle(preset) }
                    }
                }
                ForEach(ownHabits, id: \.id) { habit in
                    ChoiceRow(habit.name, selected: true) {}
                }
                SomethingElseRow { navigator.start(.habitNew) }
            }
        }
    }

    private var done: some View {
        FlowPage(
            "You\u{2019}re all set!", page: 2, of: Self.pages, centered: true,
            back: { go(areas.contains(.habits) ? 1 : 0) },
            primary: FlowAction("Start", enabled: !saving) { Task { await start() } })
    }

    // MARK: Saving

    /// Habits made from "Something else" while the flow was open.
    private var ownHabits: [Habit] {
        let presets = Set(HabitPreset.all.map { $0.name.lowercased() })
        return journal.activeHabits.filter { !presets.contains($0.name.lowercased()) }
    }

    private func made(_ name: String) -> Bool {
        journal.habits.contains { $0.name.lowercased() == name.lowercased() }
    }

    /// Stops at the first habit that is not saved, leaving its words in the bar; the ones before it stay made.
    private func start() async {
        saving = true
        defer { saving = false }
        if areas.contains(.habits) {
            for preset in HabitPreset.all where picked.contains(preset) && !made(preset.name) {
                let receipt = await journal.run(HabitCreate.self, preset.input, confirmed: true)
                guard receipt?.outcome == .applied else { return }
            }
        }
        _ = try? await journal.runner.run(
            AreasSet.self, .init(area: .food, on: areas.contains(.food)), ctx: journal.context(via: .sheet), confirmed: true)
        // Each create posted its own Undo; none of them belongs on a fresh Today.
        journal.dismissOffer()
        app.finishFirstRun(areas: areas)
    }
}

/// The way to a habit with its own name: no tick, quieter than the presets.
private struct SomethingElseRow: View {
    let action: () -> Void
    @Environment(\.look) private var look

    var body: some View {
        Button(action: action) {
            Text("Something else")
                .type(TypeScale.bodyL, .muted)
                .multilineTextAlignment(.leading)
                .padding(.horizontal, Space.l)
                .padding(.vertical, Space.xs)
                .frame(maxWidth: .infinity, minHeight: ChoiceRow.height, alignment: .leading)
                .background(look.palette.surface.color, in: RoundedRectangle(cornerRadius: look.corner(Radius.tile)))
                .overlay(
                    RoundedRectangle(cornerRadius: look.corner(Radius.tile))
                        .strokeBorder(look.palette.line.color, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

extension TrackArea {
    fileprivate var name: String {
        switch self {
        case .habits: "Habits"
        case .food: "Food"
        case .training: "Training"
        case .mood: "Mood"
        }
    }
}

extension Set {
    fileprivate mutating func toggle(_ member: Element) {
        if contains(member) { remove(member) } else { insert(member) }
    }
}
