import Kit
import Store
import SwiftUI

/// The date with its arrows, the round Settings button, and the day line under them.
struct DayHeader: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View { Text("Day").type(TypeScale.label, .muted) }
}
