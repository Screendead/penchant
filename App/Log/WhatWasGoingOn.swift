import Kit
import Store
import SwiftUI

/// The optional page after a log: one-tap answers that amend the entry.
struct WhatWasGoingOn: View {
    let entryID: String
    let done: () -> Void
    @Environment(JournalModel.self) private var journal

    init(entryID: String, done: @escaping () -> Void) {
        self.entryID = entryID
        self.done = done
    }

    var body: some View { Stub(name: "What was going on?", close: done) }
}
