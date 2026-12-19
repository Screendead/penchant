import Engine
import Kit
import Store
import SwiftUI

/// An entry's amount, time and context again, and Delete.
struct EntryEditFlow: View {
    let entryID: String
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    /// The entry as the flow opened on it, so the pages stay while a delete closes the flow.
    @State private var kept: Entry?

    init(entryID: String) { self.entryID = entryID }

    var body: some View {
        Group {
            if let entry = journal.entry(entryID) ?? kept {
                EntryPages(
                    habitID: entry.viceID, day: journal.days.day(containing: entry.createdAt.date), editing: entry,
                    amount: journal.amount(of: entry)
                )
                .id(entryID)
            } else {
                FlowPage("That entry isn't there any more.", leave: FlowAction("Close") { navigator.endFlow() })
            }
        }
        .task { kept = journal.entry(entryID) }
    }
}
