import Kit
import Store
import SwiftUI

/// Confirms "Start a new journal".
struct StartNewJournalScreen: View {
    let back: () -> Void
    @Environment(AppModel.self) private var app

    init(back: @escaping () -> Void) { self.back = back }

    var body: some View { Stub(name: "Start a new journal") }
}
