import Kit
import Store
import SwiftUI

/// This sign-in would open a new, empty journal while this phone holds another sign-in's.
struct SecondAccountScreen: View {
    @Environment(AppModel.self) private var app
    @State private var problem: String?

    var body: some View {
        FlowPage(
            "This sign-in opens a new, empty journal",
            primary: FlowAction("Go back") { Task { await goBack() } },
            secondary: FlowAction("Open a new journal") { app.openEmptyJournal() }
        ) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Your journal on this phone belongs to another sign-in.")
                    .type(TypeScale.bodyL)
                    .fixedSize(horizontal: false, vertical: true)
                ProblemLine(text: problem)
            }
        }
    }

    private func goBack() async {
        if await app.signOut() != nil { problem = "Couldn't go back. Try again." }
    }
}
