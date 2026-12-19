import CoachPhone
import Kit
import SwiftUI

// Owner 6. `ask`: quick questions about the journal. Claude writes read-only queries; the phone runs them and
// draws every figure from the cells, so no row leaves the device.

@MainActor struct QuickQuestions: AbilityHandling {
    func needs(_ ask: CoachAsk, context: PhoneTierContext) -> Set<ConsentArea> { [.habits] }
}

/// The on-device query database (`insights-and-models.md` 2a): read-only, one statement, the columns of ticked
/// areas only, 250 ms, 500 rows, 256 KB.
protocol JournalQuerying: Sendable {
    func run(_ sql: String, areas: Set<ConsentArea>) async -> QueryOutcome
}

enum QueryOutcome: Equatable, Sendable {
    case rows(AnswerTable, areas: Set<ConsentArea>)
    /// "not_read_only", "area", "too_slow", "too_big", "syntax".
    case refused(String)
}

struct AnswerTableView: View {
    let table: AnswerTable

    var body: some View {
        CoachCard {
            ForEach(Array(table.rows.enumerated()), id: \.offset) { row in
                HStack {
                    ForEach(Array(row.element.enumerated()), id: \.offset) { cell in
                        Text(cell.element).type(TypeScale.bodyL).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            if table.rows.isEmpty { Text("No matches").type(TypeScale.bodyL, .muted) }
        }
    }
}
