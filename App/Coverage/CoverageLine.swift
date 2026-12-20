import Engine
import Kit
import SwiftUI

/// What a chart, a figure or a report shows in place of numbers it cannot vouch for: "Loading the year" while the
/// range loads, and how much of it this phone holds when the rest cannot be read. Nothing for a complete range.
struct CoverageLine: View {
    let coverage: Coverage
    /// The range in words, as its picker names it: "the year", "all of it".
    let range: String
    @Environment(JournalModel.self) private var journal

    var body: some View {
        switch coverage {
        case .complete: EmptyView()
        case .loading: Text("Loading \(range)").type(TypeScale.bodyL, .muted)
        case .partial(let from):
            Text("This phone has your entries from \(journal.chartDay(from)). The rest loads when you're online.")
                .type(TypeScale.bodyL, .muted)
        }
    }
}

extension View {
    /// Greys a figure drawn from a range that is not complete.
    func vouched(_ coverage: Coverage) -> some View { opacity(coverage.isComplete ? 1 : 0.35) }
}
