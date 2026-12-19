import Actions
import Engine
import Kit
import Store
import SwiftUI

/// Where the plan starts: four levels, which are programme weeks 1, 3, 5 and 7. Picking one starts the plan afresh
/// from it and keeps every log.
struct StartWeekFlow: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    @State private var picked: Int64?
    @State private var saving = false

    static let levels: [(week: Int64, title: String)] = [
        (1, "Starting from little"),
        (3, "I walk, but don’t exercise"),
        (5, "I’m active"),
        (7, "I train most weeks"),
    ]

    var body: some View {
        let current = picked ?? journal.trainingProfile?.startWeek
        FlowPage("Where are you starting from?", leave: FlowAction("Close") { navigator.endFlow() }) {
            VStack(spacing: ChoiceRow.gap) {
                ForEach(Self.levels, id: \.week) { level in
                    ChoiceRow(level.title, selected: current == level.week) {
                        guard !saving else { return }
                        Task { await save(level.week) }
                    }
                }
            }
        }
    }

    private func save(_ week: Int64) async {
        picked = week
        saving = true
        defer { saving = false }
        let receipt = await journal.run(TrainingSetStartWeek.self, .init(week: week), confirmed: true)
        if receipt?.outcome == .applied { navigator.endFlow() } else { picked = nil }
    }
}
