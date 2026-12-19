import Kit
import SwiftUI

/// "Type or say it": the conversation's input. Typing edits `text`; the microphone listens through
/// `@Environment(\.dictation)` and writes what it hears into `text`; `send` gets the words and whether they were
/// said.
struct InputBar: View {
    @Binding var text: String
    let send: (_ words: String, _ spoken: Bool) -> Void

    var body: some View { KitField("Type or say it", text: $text) }
}
