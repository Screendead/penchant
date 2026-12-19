import Kit
import SwiftUI

/// Mood, logging and editing in one flow: the wheel, then a word, tags and a note. `entryID` ties a new mood to
/// the entry it was asked after; `editing` opens an existing mood with Delete.
struct MoodFlow: View {
    let entryID: String?
    let editing: String?
    @Environment(Navigator.self) private var navigator

    init(entryID: String? = nil) {
        self.entryID = entryID
        editing = nil
    }

    init(editing id: String) {
        entryID = nil
        editing = id
    }

    var body: some View { Stub(name: "Mood", close: { navigator.endFlow() }) }
}
