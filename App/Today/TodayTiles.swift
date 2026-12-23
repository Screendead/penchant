import Kit
import SwiftUI

/// Under the habits, side by side: today's session when Training is on and one is due or done, and the day's food
/// when Food is on.
struct TodayTiles: View {
    @Environment(JournalModel.self) private var journal

    var body: some View {
        let session = journal.chosen.contains(.training) ? TodaySession.find(journal) : nil
        let food = journal.chosen.contains(.food)
        if session != nil || food {
            AdaptiveRow(spacing: HabitTiles.gap) {
                if let session { TodaySessionCard(session: session) }
                if food { TodayProteinLine() }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

extension View {
    /// A tile on Today, filling its share of the row.
    func todayTile() -> some View {
        padding(Space.s)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .frame(minHeight: Sizes.hitTarget)
            .card(.tile)
    }
}
