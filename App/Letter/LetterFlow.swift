import Engine
import Kit
import Store
import SwiftUI

/// The letter's confirm: the period, what would be sent, Send and write. The long owner brings the counts, "See
/// everything sent", the working page with Stop, and the letter itself.
struct LetterFlow: View {
    @State private var span: LetterSpan
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal

    init(span: LetterSpan?) { _span = State(initialValue: span ?? .threeMonths) }

    var body: some View {
        let range = span.range(today: journal.today)
        FlowPage(
            "A letter about", eyebrow: "\(journal.dayWords(range.lowerBound)) to \(journal.dayWords(range.upperBound))",
            leave: FlowAction("Close") { navigator.endFlow() }, primary: FlowAction("Send and write", enabled: false) {}
        ) {
            VStack(spacing: ChoiceRow.gap) {
                ForEach(LetterSpan.allCases, id: \.self) { choice in
                    ChoiceRow(choice.name, selected: choice == span) { span = choice }
                }
            }
        }
    }
}

/// One saved letter: its title, period and words, with Share, Print and Copy.
struct LetterScreen: View {
    let letterID: String
    @Environment(Navigator.self) private var navigator
    @Environment(PatternsModel.self) private var patterns
    @Environment(JournalModel.self) private var journal

    var body: some View {
        Page("Look back", back: { navigator.back() }) {
            if let letter = patterns.letters.first(where: { $0.id == letterID }) {
                Text(LetterWords.title(letter, journal: journal)).type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            } else {
                Text("Letter deleted").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            }
        }
    }
}
