import Engine
import Kit
import Store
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
        case .loading: line("Loading \(range)")
        case .partial(let from): line("This phone has your entries from \(day(from)). The rest loads when you're online.")
        }
    }

    private func line(_ words: String) -> some View {
        Text(words).type(TypeScale.bodyL, .muted).frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "3 March", with the year when it is not this one.
    private func day(_ day: DayKey) -> String {
        var style = Date.FormatStyle(locale: journal.locale, timeZone: journal.timeZone).day().month(.wide)
        if day.year != journal.today.year { style = style.year() }
        style.calendar = Calendar(identifier: .gregorian)
        return journal.days.start(of: day).addingTimeInterval(12 * 3600).formatted(style)
    }
}

extension View {
    /// Greys a figure drawn from a range that is not complete.
    func vouched(_ coverage: Coverage) -> some View { opacity(coverage.isComplete ? 1 : 0.35) }
}
