import Engine
import Kit
import Store
import SwiftUI

/// History › Look back: the year (always here, on the strip only in season), letters, past weeks, marked dates.
struct LookBackScreen: View {
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(PatternsModel.self) private var patterns

    private var year: Int { Year.inSeason(journal.today) ?? journal.today.year - 1 }

    var body: some View {
        Page("History", back: { navigator.back() }) {
            Text("Look back").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0) {
                LinkRow("Your \(String(year))") { navigator.open(.year(year)) }
                LinkRow("Write my year") { navigator.start(.letterWrite(.thisYear)) }
            }
            .padding(.top, Space.xxl)

            PatternsHeading("Letters")
            VStack(alignment: .leading, spacing: 0) {
                ForEach(patterns.letters, id: \.id) { letter in
                    LinkRow(LetterWords.title(letter, journal: journal)) { navigator.open(.letter(id: letter.id)) }
                }
                LinkRow("Write a letter") { navigator.start(.letterWrite(nil)) }
            }
            .padding(.top, Space.s)

            if let last = patterns.lastWeekBuilt {
                PatternsHeading("Weeks")
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(0..<4, id: \.self) { n in
                        let week = last.adding(days: -7 * n)
                        LinkRow(WeekWords.span(week, journal: journal)) { navigator.start(.week(week)) }
                    }
                }
                .padding(.top, Space.s)
            }

            PatternsHeading("Marked dates")
            MarkedDates()
        }
        .task { await patterns.refresh(journal) }
    }
}

/// A day and a name. The changes owner makes it a two-page flow whose last primary is the only write
/// (`marker.add`), with the Undo bar after.
struct MarkDateFlow: View {
    var habitID: String? = nil
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @State private var name = ""
    @State private var day = Date()

    var body: some View {
        FlowPage(
            "What happened?", leave: FlowAction("Close") { navigator.endFlow() },
            primary: FlowAction("Mark it", enabled: false) {}
        ) {
            KitField("New job", text: $name)
            DatePicker("When", selection: $day, in: ...journal.clock(), displayedComponents: .date)
                .type(TypeScale.rowTitle)
                .padding(.top, Space.l)
        }
    }
}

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

enum LetterWords {
    /// "Mon 1 Jun to Mon 30 Nov": the days the letter covers.
    @MainActor static func title(_ letter: SavedLetter, journal: JournalModel) -> String {
        let from = journal.days.day(containing: Date(timeIntervalSince1970: Double(letter.fromMs) / 1000))
        let to = journal.days.day(containing: Date(timeIntervalSince1970: Double(letter.toMs) / 1000))
        return "\(journal.dayWords(from)) to \(journal.dayWords(to))"
    }
}
