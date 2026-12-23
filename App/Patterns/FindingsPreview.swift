import Engine
import Kit
import SwiftUI

/// Settings › About › Diagnostics › What goes with what: the model's findings on this person's own journal, for them to
/// judge before any page shows one.
struct FindingsPreview: View {
    let back: () -> Void
    @Environment(JournalModel.self) private var journal
    @Environment(PatternsModel.self) private var patterns

    var body: some View {
        AboutPage(title: "What goes with what", eyebrow: "Diagnostics", back: back) {
            Text("Worked out on this phone. Nothing here shows anywhere else yet.").type(TypeScale.body, .muted).padding(.top, Space.s)
            if let report = patterns.report {
                if let learning = report.learning {
                    Text(learning.text).type(TypeScale.bodyL).padding(.top, RowGroup<EmptyView>.gap)
                } else {
                    let found = report.patterns.filter { $0.grade != .early }, early = report.patterns.filter { $0.grade == .early }
                    lines("Found", found.map { ($0.text, $0.figures) }, none: "Nothing sure enough yet.")
                    if !early.isEmpty { lines("Not sure yet", early.map { ($0.text, nil) }) }
                    if !report.notClear.isEmpty { lines("Nothing clear", report.notClear.map { ($0.text, nil) }) }
                }
            } else {
                Text("Working it out").type(TypeScale.bodyL, .muted).padding(.top, RowGroup<EmptyView>.gap)
            }
        }
        .task { await patterns.refresh(journal, fresh: true) }
    }

    @ViewBuilder private func lines(_ title: String, _ rows: [(text: String, figures: String?)], none: String? = nil) -> some View {
        GroupLabel(title).padding(.top, RowGroup<EmptyView>.gap)
        if rows.isEmpty, let none { Text(none).type(TypeScale.bodyL).padding(.top, Space.s) }
        ForEach(rows, id: \.text) { row in
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text(row.text).type(TypeScale.bodyL)
                if let figures = row.figures { Text(figures).type(TypeScale.bodyS, .muted) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, Space.m)
            .accessibilityElement(children: .combine)
        }
    }
}
