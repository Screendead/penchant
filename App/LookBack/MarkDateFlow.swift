import Engine
import Kit
import Store
import SwiftUI

/// A day and a name. The changes owner makes it a two-page flow whose last primary is the only write
/// (`marker.add`), with the Undo bar after.
struct MarkDateFlow: View {
    var habitID: String? = nil
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @State private var name = ""
    @State private var day = Date()

    var body: some View {
        FlowPage(
            "What happened?", leave: FlowAction("Close") { navigator.endFlow() },
            primary: FlowAction("Mark it", enabled: false) {}
        ) {
            KitField("New job", text: $name)
            DatePicker("When", selection: $day, in: ...journal.clock(), displayedComponents: .date)
                .type(TypeScale.rowTitle)
                .padding(.top, Space.l)
        }
    }
}
