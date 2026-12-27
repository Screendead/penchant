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
    /// Any week of the programme, dialled.
    @State private var week: Double?

    static let levels: [(week: Int64, title: String)] = [
        (1, "Starting from little"),
        (3, "I walk, but don’t exercise"),
        (5, "I’m active"),
        (7, "I train most weeks"),
    ]

    var body: some View {
        let current = picked ?? journal.trainingProfile?.startWeek
        FlowSteps(week != nil, id: week != nil) { _ in
            if let week { weeks(week) } else { levels(current) }
        }
    }

    private func weeks(_ week: Double) -> some View {
        FlowPage(
            "Which week?", back: { self.week = nil }, leave: FlowAction("Close") { navigator.endFlow() },
            primary: FlowAction("Start from week \(Int(week))", enabled: !saving) { Task { await save(Int64(week)) } }
        ) {
            AmountStepper(
                value: Binding { week } set: { self.week = $0 }, unit: "of \(TrainingProfile.programmeWeeks)",
                in: 1...Double(TrainingProfile.programmeWeeks), whole: true
            )
            .padding(.top, Space.xxl)
        }
    }

    private func levels(_ current: Int64?) -> some View {
        FlowPage("Where are you starting from?", leave: FlowAction("Close") { navigator.endFlow() }) {
            VStack(spacing: ChoiceRow.gap) {
                ForEach(Self.levels, id: \.week) { level in
                    ChoiceRow(level.title, selected: current == level.week) {
                        guard !saving else { return }
                        Task { await save(level.week) }
                    }
                }
                ChoiceRow("Another week", quiet: true) { week = Double(journal.programmeWeek ?? 1) }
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
