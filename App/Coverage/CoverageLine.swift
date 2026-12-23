import Engine
import Kit
import SwiftUI

/// What a chart, a figure or a report shows in place of numbers it cannot vouch for: "Loading the year" while the
/// range loads, and offline only that it syncs later. Nothing for a complete range.
struct CoverageLine: View {
    let coverage: Coverage
    /// The range in words, as its picker names it: "the year", "all of it".
    let range: String

    var body: some View {
        switch coverage {
        case .complete: EmptyView()
        case .loading: line("Loading \(range)")
        case .partial: line("Syncs when you're back online.")
        }
    }

    private func line(_ words: String) -> some View {
        Text(words).type(TypeScale.bodyL, .muted).frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension View {
    /// Greys a figure drawn from a range that is not complete.
    func vouched(_ coverage: Coverage) -> some View { opacity(coverage.isComplete ? 1 : 0.35) }
}
