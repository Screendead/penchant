import Kit
import SwiftUI
import Wire

/// The card Siri shows after "Log wine in Penchant": the receipt's words and Undo. With no request it is words
/// alone: the far-above-usual question, a refusal, or the log already taken back.
struct LogSnippet: View {
    let outcome: SurfaceOutcome
    let theme: Theme

    var body: some View { Card(outcome: outcome).dressed(theme) }
}

/// Paints its own surface: Siri's backdrop is the system's, which a dark theme's ink cannot stand on.
private struct Card: View {
    let outcome: SurfaceOutcome
    @Environment(\.look) private var look

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.m) {
            Text(outcome.words)
                .type(TypeScale.bodyL)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            if outcome.result == .done, let request = outcome.request {
                Button(intent: UndoLogIntent(LastLog(requestId: request.requestId, habitId: request.habitId, at: request.madeAt))) {
                    Text("Undo").underline().type(TypeScale.body)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(Space.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(look.palette.surface.color)
    }
}
