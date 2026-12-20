import Engine
import Kit
import Store
import SwiftUI

/// The one-page report: which habits, how far back, then the page itself and Share. Nothing is written; the PDF
/// leaves only by the share sheet.
struct ReportFlow: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @State private var page: Int
    @State private var options: ReportOptions
    @State private var read: RangeRead?

    /// `startingAt`: the page a render opens on.
    init(habitID: String?, startingAt page: Int = 0) {
        _options = State(initialValue: ReportOptions(habitIDs: habitID.map { [$0] } ?? []))
        _page = State(initialValue: page)
    }

    var body: some View {
        let leave = FlowAction("Close") { navigator.endFlow() }
        switch page {
        case 0:
            FlowPage(
                "Which habits?", page: 0, of: 3, leave: leave,
                primary: FlowAction("Next", enabled: !options.habitIDs.isEmpty) { page = 1 }
            ) {
                VStack(spacing: ChoiceRow.gap) {
                    ForEach(journal.activeHabits, id: \.id) { habit in
                        let on = options.habitIDs.contains(habit.id)
                        ChoiceRow(habit.name, habitSlot: journal.slot(of: habit.id), selected: on) {
                            if on { options.habitIDs.removeAll { $0 == habit.id } } else { options.habitIDs.append(habit.id) }
                        }
                    }
                }
            }
        case 1:
            FlowPage("How far back?", page: 1, of: 3, back: { page = 0 }, leave: leave) {
                VStack(spacing: ChoiceRow.gap) {
                    ForEach(ReportOptions.Period.allCases, id: \.self) { period in
                        ChoiceRow(period.name, selected: options.period == period) {
                            options.period = period
                            page = 2
                        }
                    }
                }
            }
        default:
            let coverage = read?.coverage ?? .loading
            FlowPage(
                "Your report", page: 2, of: 3, back: { page = 1 }, leave: leave,
                primary: FlowAction("Share", enabled: coverage.isComplete) {},
                secondary: FlowAction(options.notes ? "Leave notes out" : "Include notes") { options.notes.toggle() }
            ) {
                if coverage.isComplete {
                    ReportPage(
                        data: ReportData.make(options, book: journal.figureBook(history: read?.history), locked: 0, locale: journal.locale),
                        paper: options.paper)
                } else if case .partial = coverage {
                    Text("This phone doesn't have all of those weeks yet").type(TypeScale.bodyL, .muted)
                } else {
                    CoverageLine(coverage: coverage, range: "your report")
                }
            }
            .task(id: options.period) {
                read = await journal.rangeRead(from: options.period.start(today: journal.today).adding(days: -28))
            }
        }
    }
}

/// One printed page, black on white whatever the theme; `ImageRenderer` draws the same view into the PDF.
struct ReportPage: View {
    let data: ReportData
    let paper: ReportOptions.Paper

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text("Penchant").type(TypeScale.label).foregroundStyle(PrintInk.faint)
            Text(data.period).type(TypeScale.displayL).foregroundStyle(PrintInk.ink)
            ForEach(data.habits) { habit in
                Text(habit.name).type(TypeScale.displayM).foregroundStyle(PrintInk.ink)
                Text(habit.topLine).type(TypeScale.bodyL).foregroundStyle(PrintInk.ink)
            }
            Spacer(minLength: 0)
        }
        .padding(Space.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
        .aspectRatio(paper.size.width / paper.size.height, contentMode: .fit)
        .background(PrintInk.paper)
        .overlay { Rectangle().stroke(PrintInk.faint, lineWidth: 1) }
    }
}
