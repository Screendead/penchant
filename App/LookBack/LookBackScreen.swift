import Engine
import Kit
import Store
import SwiftUI

/// History › Look back: the year (always here, on the strip only in season), letters, past weeks, marked dates.
struct LookBackScreen: View {
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(PatternsModel.self) private var patterns

    /// The year in season, else last year, and the one before it while the journal reaches back that far.
    private var years: [Int] {
        let first = Year.inSeason(journal.today) ?? journal.today.year - 1
        let began = journal.habits.map { journal.days.day(containing: $0.createdAt.date).year }.min()
        return began.map { $0 < first } == true ? [first, first - 1] : [first]
    }

    var body: some View {
        Page("History", back: { navigator.back() }) {
            Text("Look back").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(years, id: \.self) { year in
                    LinkRow("Your \(String(year))") { navigator.open(.year(year)) }
                }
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

            PatternsHeading("What changed and when")
            MarkedDates()
        }
        .task { await patterns.refresh(journal) }
    }
}
