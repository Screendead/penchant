import Engine
import Kit
import Store
import SwiftUI

/// A session in the conversation: its first exercise moving, its name and length, and Start.
struct SessionPreviewCard: View {
    let ref: String
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(SessionHost.self) private var host

    var body: some View {
        if let planned = journal.scheduled().first(where: { $0.ref == ref }) {
            let today = journal.days.day(containing: planned.at) == journal.today
            VStack(alignment: .leading, spacing: Space.s) {
                HStack(spacing: Space.m) {
                    ExerciseFigure(figure: Fig.id(for: planned.plan)).frame(width: 96, height: 96)
                    VStack(alignment: .leading, spacing: Space.xxs) {
                        Text(planned.plan.title).type(TypeScale.displayM)
                        Text("\(today ? "Today" : journal.dayWords(journal.days.day(containing: planned.at))) \(journal.timeWords(planned.at)), \(planned.plan.minutes) min")
                            .type(TypeScale.body, .muted)
                    }
                }
                if today, let eased = journal.eased(planned) { Text(eased).type(TypeScale.body, .muted) }
                HStack(spacing: Space.s) {
                    if today, host.run == nil {
                        PrimaryButton("Start") {
                            try? host.start(planned.plan, ref: SessionRef.parse(planned.ref.map(JSONValue.string)), from: .coach)
                            navigator.start(.player)
                        }
                    }
                    SecondaryPill("See it", says: "See the session") { navigator.start(.plannedSession(ref: ref)) }
                }
            }
            .padding(Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(.pane)
        }
    }
}
