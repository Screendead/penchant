import Kit
import Store
import SwiftUI

/// An entry's amount, time and context again, and Delete.
struct EntryEditFlow: View {
    let entryID: String
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    init(entryID: String) { self.entryID = entryID }

    var body: some View { Stub(name: "Edit entry", close: { navigator.endFlow() }) }
}
