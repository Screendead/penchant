import Kit
import SwiftUI

/// Under the habit rows, side by side: today's session when Training is on and one is due or done, and the day's
/// protein when Food is on.
struct TodayTiles: View {
    @Environment(JournalModel.self) private var journal

    var body: some View {
        let session = journal.chosen.contains(.training) ? TodaySession.find(journal) : nil
        let food = journal.chosen.contains(.food)
        if session != nil || food {
            AdaptiveRow(spacing: Space.s) {
                if let session { TodaySessionCard(session: session) }
                if food { TodayProteinLine() }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

extension View {
    /// A tile on Today: the strip's ground and corner, filling its share of the row.
    func todayTile() -> some View { modifier(TodayTile()) }
}

private struct TodayTile: ViewModifier {
    @Environment(\.look) private var look

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: look.corner(Radius.tile))
        content
            .padding(Space.m)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .frame(minHeight: Sizes.hitTarget)
            .background(look.palette.surface2.color, in: shape)
            .contentShape(shape)
    }
}
