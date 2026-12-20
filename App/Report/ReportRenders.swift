import Engine
import SwiftUI

enum ReportRenders {
    /// A range read made before the view is drawn, so a printed page can show a year.
    @MainActor private final class Held {
        var read: RangeRead?
    }

    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("report-habits", seed: .longHistory) { _ in ReportFlow(habitID: nil) },
            RenderCase("report-period", seed: .longHistory) { journal in
                ReportFlow(habitID: journal.activeHabits.first?.id, startingAt: 1)
            },
            RenderCase("report-preview", seed: .longHistory) { journal in
                ReportFlow(habitID: wine(journal), startingAt: 2)
            },
            RenderCase("report-not-covered", seed: .longHistory) { journal in
                ReportFlow(habitID: wine(journal), startingAt: 2, coverage: .partial(from: journal.today.adding(days: -9)))
            },
            page("report-page-strength", period: .fourWeeks) { wine($0) },
            page("report-page-count", period: .fourWeeks) { journal in journal.habits.first { $0.name == "Vape" }?.id },
            page("report-page-year", period: .twelveMonths) { wine($0) },
            page("report-page-year-grid", period: .twelveMonths, sheet: 1) { wine($0) },
        ]
    }

    @MainActor private static func wine(_ journal: JournalModel) -> String? {
        journal.habits.first { $0.name == "Wine" }?.id
    }

    /// One printed page at A4, from the same read and figures the flow uses.
    @MainActor private static func page(
        _ name: String, period: ReportOptions.Period, sheet: Int = 0, habit: @escaping @MainActor (JournalModel) -> String?
    ) -> RenderCase {
        let held = Held()
        let paper = ReportOptions.Paper.a4
        return RenderCase(
            name, seed: .longHistory, size: CGSize(width: paper.size.width, height: paper.size.height),
            prepare: { journal in held.read = await journal.rangeRead(from: period.start(today: journal.today)) }
        ) { journal in
            let options = ReportOptions(habitIDs: habit(journal).map { [$0] } ?? [], period: period, paper: paper)
            let lines = Dictionary(journal.habits.compactMap { h in h.line.map { (h.id, $0) } }, uniquingKeysWith: { a, _ in a })
            let data = ReportData.make(
                options, book: journal.figureBook(history: held.read?.history), lines: lines, locale: journal.locale)
            let sheets = ReportSheet.pages(data, paper: paper)
            ReportPage(data: data, sheet: sheets[min(sheet, sheets.count - 1)], number: sheet + 1, of: sheets.count, paper: paper)
        }
    }
}
