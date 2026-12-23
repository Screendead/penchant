import Engine
import Kit
import Store
import SwiftUI

/// On a habit's page, above its Patterns row: what its journal shows, from the kept report, so the page never runs the
/// engine.
struct HabitPatterns: View {
    let habitID: String
    @Environment(PatternsModel.self) private var patterns

    var body: some View {
        if let report = patterns.report {
            let described = report.descriptions(for: habitID)
            if !described.isEmpty {
                VStack(alignment: .leading, spacing: Space.xl) {
                    ForEach(described.prefix(2), id: \.self) { DescriptionCard(habit: nil, description: $0) }
                }
                .padding(.top, RowGroup<EmptyView>.gap)
            }
        }
    }
}
