import Kit
import SwiftUI

/// Every shared control on one page, in each theme: what to look at after changing Kit.
enum BenchRenders {
    @MainActor static var cases: [RenderCase] {
        [Theme.paper, .neon, .terminal].flatMap { theme in
            [
                RenderCase("bench-controls-\(theme.id)", theme: theme, time: 2.3) { _ in Bench() },
                RenderCase("bench-pushed-\(theme.id)", theme: theme, time: 2.3) { _ in PrivacySettingsScreen() },
                RenderCase("bench-food-\(theme.id)", theme: theme, time: 2.3, prepare: SpineRenders.chooseFood) { journal in
                    BenchPlace(.food)
                },
                RenderCase("bench-history-\(theme.id)", theme: theme, time: 2.3) { _ in BenchPlace(.history) },
                RenderCase("bench-long-\(theme.id)", theme: theme, time: 2.3) { _ in
                    Page("Bench", back: {}) { RowGroup("A long card") { ForEach(0..<300, id: \.self) { i in LinkRow("Row \(i)") {} } } }
                },
                RenderCase("bench-question-\(theme.id)", theme: theme, time: 2.3) { _ in
                    FlowPage(
                        "How strong is it?", page: 1, of: 3, back: {}, leave: FlowAction("Close") {},
                        primary: FlowAction("Save") {}, secondary: FlowAction("Skip") {}
                    ) {
                        VStack(spacing: ChoiceRow.gap) {
                            ChoiceRow("Filter", habitSlot: 1, selected: true) {}
                            ChoiceRow("Espresso", habitSlot: 1, selected: false) {}
                        }
                    }
                },
            ]
        }
    }
}

extension BenchRenders {
    /// The pages of lists, in every theme.
    static let names = [
        "settings", "settings-privacy", "settings-tracking-food", "settings-appearance", "kitchen", "kitchen-item", "kitchen-empty",
        "household", "children", "child", "foods", "foods-empty", "weight-page", "when-you-eat", "habit-coffee", "habit-entries", "journal",
        "journal-empty", "mood-history", "meal-week", "patterns", "look-back", "habit-edit", "coach-coffees", "coach-undone", "coach-blocks-a", "reply-try",
    ]

    static func pages(of all: [RenderCase]) -> [RenderCase] {
        all.filter { names.contains($0.name) }.flatMap { page in [Theme.paper, .neon, .terminal].map(page.dressed) }
    }
}

private struct BenchPlace: View {
    let place: Place
    @Environment(Navigator.self) private var navigator

    init(_ place: Place) { self.place = place }

    var body: some View { Shell().onAppear { navigator.show(place) } }
}

private struct Bench: View {
    @State private var range = 1

    var body: some View {
        Page("Bench", back: {}) {
            VStack(alignment: .leading, spacing: Space.s) {
                PrimaryButton("Save entry") {}
                HStack(spacing: Space.s) {
                    QuietButton("Cancel") {}
                    RoundButton("+1", says: "Log one") {}
                    GlyphButton(says: "Next") {} mark: { AppIcon(.settings) }
                    Chip("95 mg")
                }
                Segments("Range", [.init(0, "Day"), .init(1, "Week"), .init(2, "Month")], selected: range) { range = $0 }
                RowGroup("A settings card") {
                    LinkRow("Appearance", value: "Paper") {}
                    SwitchRow("Reduce motion", on: .constant(true))
                    ValueRow("Recovery key", value: "Saved")
                }
                Pane { Text("Three coffees before noon, most days.").type(TypeScale.bodyL) }
            }
        }
    }
}
