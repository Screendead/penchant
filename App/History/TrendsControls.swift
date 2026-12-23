import Engine
import Kit
import Store
import SwiftUI

/// The habit Trends draws: every active habit, most logged first, then each group two or more of them share.
/// One row that scrolls sideways; the one on show is scrolled into view.
struct HabitSwitch: View {
    let selection: TrendsSelection
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look

    var body: some View {
        // The order counts every entry of the window.
        WhileShown { TrendsChoices.subjects(journal) } content: { row($0) }
    }

    private func row(_ choices: [ChartSpec.Series]) -> some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Space.l) {
                    ForEach(choices, id: \.self) { subject in
                        let here = subject.kind == selection.subject.kind && subject.id == selection.subject.id
                        Button {
                            withAnimation(look.change()) { navigator.trends = TrendsChoices.pick(subject, in: selection) }
                        } label: {
                            Text(TrendsChoices.name(subject, journal)).type(TypeScale.displayM, here ? .text : .muted)
                                .frame(minHeight: Sizes.hitTarget)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(here ? .isSelected : [])
                        .id(TrendsChoices.key(subject))
                    }
                }
            }
            // Scrolled names run on into the gutters rather than stop at a cut.
            .scrollClipDisabled()
            .onAppear { reader.scrollTo(TrendsChoices.key(selection.subject), anchor: .center) }
        }
    }
}

/// Under the chart: how far back, then the bar and the measure where there is a choice. Each change redraws the
/// chart in place.
struct TrendsControls: View {
    let selection: TrendsSelection
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look

    var body: some View {
        let measures = TrendsChoices.measures(for: selection.subject, journal)
        let bars = selection.view == .line
        VStack(alignment: .leading, spacing: Space.s) {
            Segments(
                "Range", TrendsSelection.Range.allCases.map { .init($0, TrendsWords.short($0)) }, selected: selection.range
            ) { range in choose { $0.range = range } }
            if bars, measures.count > 1 {
                // Side by side while both fit at their own widths, the measure taking the rest of the row; else
                // each on its own row, full width like the range.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Space.s) {
                        bar.fixedSize(horizontal: true, vertical: false)
                        measure(measures)
                    }
                    VStack(alignment: .leading, spacing: Space.s) {
                        bar
                        measure(measures)
                    }
                }
                .measuredOnce()
            } else if bars {
                bar
            } else if measures.count > 1 {
                measure(measures)
            }
        }
    }

    private var bar: some View {
        Segments(
            "Each bar", [.init(ChartSpec.Bucket.day, "Daily"), .init(.week, "Weekly")], selected: TrendsChoices.bucket(selection)
        ) { bucket in choose { $0.bucket = bucket } }
    }

    private func measure(_ measures: [ChartSpec.Series.Measure]) -> some View {
        Segments("Measure", measures.map { .init($0, TrendsWords.measure($0)) }, selected: selection.subject.measure) {
            measure in choose { $0.subject.measure = measure }
        }
    }

    private func choose(_ change: (inout TrendsSelection) -> Void) {
        var next = selection
        change(&next)
        withAnimation(look.change()) { navigator.trends = next }
    }
}

/// What to draw with the subject: other habits, mood or weight, and one Health measure, each a chip that puts its line on
/// the chart above and takes it off again.
struct CompareChips: View {
    let selection: TrendsSelection
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.health) private var health
    @Environment(\.look) private var look
    @State private var access: [TrendsHealth: HealthAccess] = [:]

    var body: some View {
        if selection.subject.measure == .count, selection.view == .line {
            let full = selection.compared.count >= TrendsSelection.maxCompared
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Space.xs) {
                    ForEach(journal.activeHabits.filter { $0.id != selection.subject.id }, id: \.id) { habit in
                        let on = selection.compared.contains(habit.id)
                        chip(habit.name, on: on, slot: journal.slot(of: habit.id)) {
                            if on { $0.compared.removeAll { $0 == habit.id } } else { $0.compared.append(habit.id) }
                        }
                        .disabled(full && !on).opacity(full && !on ? 0.4 : 1)
                    }
                    chip("Mood", on: selection.mood) {
                        $0.mood.toggle()
                        if $0.mood { $0.weight = false }
                    }
                    chip("Weight", on: selection.weight) {
                        $0.weight.toggle()
                        if $0.weight { $0.mood = false }
                    }
                    ForEach(TrendsHealth.allCases, id: \.self) { measure in
                        if let state = access[measure], state != .unavailable {
                            let on = selection.health == measure.rawValue
                            if state == .connected {
                                chip(measure.name, on: on) { $0.health = on ? nil : measure.rawValue }
                            } else {
                                ToggleChip(measure.name, on: false) { Task { await connect(measure) } }
                            }
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollClipDisabled()
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Compare with")
            .task {
                for measure in TrendsHealth.allCases { access[measure] = await health.access(measure.topic, in: journal.healthFiles) }
            }
        }
    }

    private func chip(_ name: String, on: Bool, slot: Int? = nil, _ change: @escaping (inout TrendsSelection) -> Void) -> some View {
        ToggleChip(name, on: on, slot: slot) {
            var next = selection
            change(&next)
            withAnimation(look.change()) { navigator.trends = next }
        }
    }

    private func connect(_ measure: TrendsHealth) async {
        let files = journal.healthFiles
        guard await health.connect(measure.topic, in: files) else { return }
        access[measure] = .connected
        await health.refresh(files)
        var next = selection
        next.health = measure.rawValue
        withAnimation(look.change()) { navigator.trends = next }
    }
}

/// A small choice that is on or off, with a habit's bead when it is one.
struct ToggleChip: View {
    let title: String
    let on: Bool
    let slot: Int?
    let action: () -> Void
    @Environment(\.look) private var look

    init(_ title: String, on: Bool, slot: Int? = nil, action: @escaping () -> Void) {
        self.title = title
        self.on = on
        self.slot = slot
        self.action = action
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: look.corner(Radius.pill))
        Button(action: action) {
            HStack(spacing: Space.xs) {
                if let slot { HabitDot(slot: slot, diameter: 10) }
                Text(title).type(TypeScale.bodyS, on ? .text : .muted).fontWeight(.semibold).lineLimit(1).fixedSize()
            }
            .padding(.horizontal, Space.s)
            .frame(minHeight: Sizes.chipHeight)
            .background(on ? look.palette.surface2.color : look.palette.surface.color, in: shape)
            .overlay { shape.strokeBorder(on ? look.palette.text.color : look.palette.line.color, lineWidth: 1.5) }
            .frame(minHeight: Sizes.hitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(SkinPress(.linkRow))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// What Trends can be switched to, shared by the switch and the controls.
enum TrendsChoices {
    /// Active habits, most logged first, then the groups.
    @MainActor static func subjects(_ journal: JournalModel) -> [ChartSpec.Series] {
        TrendsWords.mostLogged(journal).map { ChartSpec.Series(.habit, id: $0.id) }
            + groups(journal).map { ChartSpec.Series(.category, id: $0, measure: groupMeasure($0, journal)) }
    }

    /// A subject whatever its measure: a group keeps its place in the switch when its measure changes.
    static func key(_ subject: ChartSpec.Series) -> String { "\(subject.kind)-\(subject.id ?? "")" }

    /// `selection` on `subject`: a habit leaves the lines it was compared with.
    static func pick(_ subject: ChartSpec.Series, in selection: TrendsSelection) -> TrendsSelection {
        var next = selection
        next.subject = subject
        next.compared.removeAll { $0 == subject.id }
        return next
    }

    @MainActor static func name(_ subject: ChartSpec.Series, _ journal: JournalModel) -> String {
        switch subject.kind {
        case .habit: subject.id.flatMap { journal.habit($0)?.name } ?? ""
        case .category: TrendsWords.group(subject.id ?? "")
        case .mood: "Mood"
        case .weight: "Weight"
        }
    }

    /// Categories two or more active habits share; "other" is no group.
    @MainActor static func groups(_ journal: JournalModel) -> [String] {
        let counts = Dictionary(grouping: journal.activeHabits.filter { $0.category != .other }, by: \.category)
        return HabitCategory.allCases.filter { (counts[$0]?.count ?? 0) > 1 }.map(\.rawValue)
    }

    /// Count for a habit; a group adds only in a shared measure, so it has Units and, where priced, Spend.
    @MainActor static func measures(for subject: ChartSpec.Series, _ journal: JournalModel) -> [ChartSpec.Series.Measure] {
        let habits = journal.activeHabits.filter {
            subject.kind == .habit ? $0.id == subject.id : $0.category.rawValue == subject.id
        }
        var out: [ChartSpec.Series.Measure] = subject.kind == .habit ? [.count] : []
        if habits.contains(where: { $0.costPerUnit != nil }) { out.append(.spend) }
        if habits.contains(where: { $0.strength != nil }) { out.append(.units) }
        return out
    }

    @MainActor static func groupMeasure(_ category: String, _ journal: JournalModel) -> ChartSpec.Series.Measure {
        measures(for: ChartSpec.Series(.category, id: category), journal).last ?? .units
    }

    /// The bar the chart draws: the chosen one, else a day up to 90 days and a week past it.
    static func bucket(_ selection: TrendsSelection) -> ChartSpec.Bucket {
        selection.bucket ?? ((selection.range.days ?? .max) > 90 ? .week : .day)
    }
}
