import Engine
import Kit
import Store
import SwiftUI

/// The year's cards. The year owner brings the frozen app's cards across.
struct YearScreen: View {
    let year: Int?
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(PatternsModel.self) private var patterns

    private var shown: Int { year ?? Year.inSeason(journal.today) ?? journal.today.year - 1 }

    var body: some View {
        let cards = Year.cards(shown, journal: patterns.input(journal).journal, today: journal.today)
        Page("Look back", back: { navigator.back() }) {
            Text("Your \(String(shown))").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            if cards.isEmpty {
                Text("Nothing logged in \(String(shown)).").type(TypeScale.body, .muted).padding(.top, Space.l)
            }
            VStack(alignment: .leading, spacing: Space.xl) {
                ForEach(cards, id: \.self) { card in
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text(YearWords.title(card, journal: journal)).type(TypeScale.rowTitle)
                        Text(YearWords.line(card)).type(TypeScale.bodyL)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.top, Space.xxl)
            LinkRow("Write my year") { navigator.start(.letterWrite(.thisYear)) }.padding(.top, Space.xxl)
        }
    }
}

enum YearWords {
    static let months = [
        "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December",
    ]

    @MainActor static func title(_ card: YearCard, journal: JournalModel) -> String {
        switch card {
        case .habit(let id, _, _, _): journal.habit(id)?.name ?? "A habit"
        case .journal: "Your journal"
        }
    }

    static func line(_ card: YearCard) -> String {
        switch card {
        case .habit(_, let total, let days, let month):
            let most = month.map { " Most in \(months[$0 - 1])." } ?? ""
            return "\(Comparison.number(total)) on \(days) \(days == 1 ? "day" : "days").\(most)"
        case .journal(let entries, let days):
            return "\(entries) \(entries == 1 ? "entry" : "entries") on \(days) \(days == 1 ? "day" : "days")."
        }
    }
}
