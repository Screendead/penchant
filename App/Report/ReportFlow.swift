import Engine
import Kit
import Store
import SwiftUI

/// The one-page report: which habits, how far back, then the pages themselves and Share. Nothing is kept; the PDF
/// leaves only by the share sheet.
struct ReportFlow: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @State private var page: Int
    @State private var options: ReportOptions
    @State private var read: RangeRead?
    @State private var index: JournalIndex?
    @State private var file: ReportFile?
    @State private var failed = false
    private let preset: String?
    private let forcedCoverage: Coverage?

    /// `startingAt`: the page a render opens on. `coverage`: what a render pretends the store vouched for.
    init(habitID: String?, startingAt page: Int = 0, coverage: Coverage? = nil) {
        preset = habitID
        forcedCoverage = coverage
        _options = State(initialValue: ReportOptions(habitIDs: habitID.map { [$0] } ?? []))
        _page = State(initialValue: page)
    }

    var body: some View {
        let leave = FlowAction("Close") { navigator.endFlow() }
        Group {
            switch page {
            case 0:
                FlowPage(
                    "Which habits?", page: 0, of: 3, leave: leave,
                    primary: FlowAction("Next", enabled: !options.habitIDs.isEmpty) { page = 1 }
                ) {
                    VStack(spacing: ChoiceRow.gap) {
                        ForEach(choosable, id: \.id) { habit in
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
                preview(leave: leave)
            }
        }
        .onAppear { options.paper = ReportOptions.Paper(region: journal.locale.region?.identifier) }
        .onDisappear {
            file?.discard()
            file = nil
        }
    }

    /// Unarchived habits that open on this phone, and the one the report was opened from even if archived.
    private var choosable: [Habit] {
        journal.habits.filter { !$0.locked && (!$0.archived || $0.id == preset) }
    }

    private struct ReadKey: Hashable {
        let period: ReportOptions.Period
        let confirmed: Bool
    }

    private func preview(leave: FlowAction) -> some View {
        let coverage = forcedCoverage ?? read?.coverage ?? .loading
        let waitingForNotes = options.notes && index == nil
        let data = coverage.isComplete ? report() : nil
        return FlowPage(
            "Your report", page: 2, of: 3, back: { page = 1 }, leave: leave,
            primary: FlowAction("Share", enabled: data != nil && !waitingForNotes && file == nil) { share(data) },
            secondary: FlowAction(options.notes ? "Leave notes out" : "Include notes") { options.notes.toggle() }
        ) {
            if let data {
                VStack(alignment: .leading, spacing: Space.l) {
                    Text("Once you share this file, it is outside Penchant's encryption for good.")
                        .type(TypeScale.bodyL, .muted)
                        .fixedSize(horizontal: false, vertical: true)
                    if failed {
                        Text("The report couldn't be made. Try again.").type(TypeScale.body, .danger)
                    }
                    let sheets = ReportSheet.pages(data, paper: options.paper)
                    ForEach(Array(sheets.enumerated()), id: \.offset) { i, sheet in
                        PaperPreview(paper: options.paper) {
                            ReportPage(data: data, sheet: sheet, number: i + 1, of: sheets.count, paper: options.paper)
                        }
                    }
                }
            } else if case .partial = coverage {
                Text("This phone doesn't have all of those weeks yet").type(TypeScale.bodyL, .muted)
            } else {
                CoverageLine(coverage: coverage, range: "your report")
            }
        }
        .task(id: ReadKey(period: options.period, confirmed: journal.windowConfirmed)) {
            guard forcedCoverage == nil else { return }
            read = nil
            read = await journal.rangeRead(from: options.period.start(today: journal.today))
        }
        .task(id: options.notes) {
            if options.notes, index == nil { index = await journal.journalIndex() }
        }
    }

    /// The figures over the read, less the entries this phone could not open, which are counted instead.
    private func report() -> ReportData? {
        guard let read else { return nil }
        let start = journal.days.start(of: options.period.start(today: journal.today))
        let chosen = Set(options.habitIDs)
        let locked = read.history.entries.filter {
            $0.locked && chosen.contains($0.viceID) && $0.createdAt.date >= start
        }.count
        var history = read.history
        history.entries = history.entries.filter { !$0.locked }
        let lines = Dictionary(journal.habits.compactMap { h in h.line.map { (h.id, $0) } }, uniquingKeysWith: { a, _ in a })
        return ReportData.make(
            options, book: journal.figureBook(history: history), lines: lines, notes: index?.items ?? [], locked: locked,
            locale: journal.locale)
    }

    private func share(_ data: ReportData?) {
        guard let data else { return }
        do {
            let made = try ReportFile.write(data, paper: options.paper)
            failed = false
            file = made
            ShareSheet.present(made.url) {
                made.discard()
                file = nil
            }
        } catch {
            failed = true
        }
    }
}

/// A printed page shrunk to the width it is given, keeping its proportions.
private struct PaperPreview<Page: View>: View {
    let paper: ReportOptions.Paper
    @ViewBuilder let page: () -> Page

    var body: some View {
        let width = CGFloat(paper.size.width), height = CGFloat(paper.size.height)
        Color.clear
            .aspectRatio(width / height, contentMode: .fit)
            .overlay(alignment: .topLeading) {
                GeometryReader { box in
                    page()
                        .scaleEffect(box.size.width / width, anchor: .topLeading)
                }
            }
            .clipped()
            .overlay { Rectangle().stroke(PrintInk.faint.opacity(0.5), lineWidth: 1) }
            .accessibilityElement(children: .combine)
    }
}
