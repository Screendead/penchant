import Kit
import SwiftUI
import Wire

/// The card Siri shows after "Log wine in Penchant": the receipt's words and Undo.
struct LogSnippet: View {
    let outcome: SurfaceOutcome
    let theme: Theme

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text(outcome.words).type(TypeScale.bodyL)
            if outcome.result == .done, let request = outcome.request {
                Button(intent: UndoLogIntent(LastLog(requestId: request.requestId, habitId: request.habitId, at: request.madeAt))) {
                    Text("Undo").underline().type(TypeScale.body)
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Space.l)
        .dressed(theme)
    }
}
