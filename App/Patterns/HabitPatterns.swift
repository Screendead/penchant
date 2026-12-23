import Engine
import Kit
import Store
import SwiftUI

/// On a habit's page, above its Patterns row: the habit's findings, then what its journal shows, labelled. Both come
/// from the kept report, so the page never runs the engine.
struct HabitPatterns: View {
    let habitID: String
    @Environment(PatternsModel.self) private var patterns

    var body: some View {
        if let report = patterns.report {
            let found = report.patterns(for: habitID)
            let described = report.descriptions(for: habitID)
            if !found.isEmpty || !described.isEmpty {
                VStack(alignment: .leading, spacing: Space.xl) {
                    ForEach(found) { PatternCard(pattern: $0) }
                    ForEach(described.prefix(2), id: \.self) { DescriptionCard(habit: nil, description: $0) }
                }
                .padding(.top, RowGroup<EmptyView>.gap)
            }
        }
    }
}
