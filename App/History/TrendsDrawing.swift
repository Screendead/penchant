import Engine
import Foundation
import Store

/// Everything History draws for one selection, worked out once per read and held with it: a redraw makes none of it
/// again, and a finger on the chart reads `readouts`.
struct TrendsDrawing: Sendable {
    let figures: TrendsFigures
    let chart: ChartFigures
    let readouts: [BucketReadout?]
    /// The subject's amount in each hour and on each weekday, Monday first.
    let hours: [Double]
    let weekdays: [Double]
    let triggers: TriggerBreakdown

    static func make(_ selection: TrendsSelection, book: FigureBook, locale: Locale) -> TrendsDrawing {
        let chart = ChartFigures(selection.spec, book: book, locale: locale)
        func alone(_ view: ChartSpec.View) -> [Double] {
            let spec = ChartSpec(series: [selection.subject], rangeDays: selection.range.days, view: view)
            return ChartFigures(spec, book: book, locale: locale).series.first?.values ?? []
        }
        return TrendsDrawing(
            figures: TrendsFigures.make(selection, book: book, chart: chart, locale: locale), chart: chart,
            readouts: chart.starts.indices.map { TrendsFigures.readout(selection, bucket: $0, book: book, chart: chart, locale: locale) },
            hours: alone(.hours), weekdays: alone(.weekdays), triggers: TriggerBreakdown.make(selection, book: book))
    }
}

/// The live window's drawing, shown greyed while a range loads: made at most once for each selection and day.
@MainActor final class WindowDrawing {
    private var held: (selection: TrendsSelection, today: DayKey, uses: Int, drawing: TrendsDrawing)?

    nonisolated init() {}

    func of(_ selection: TrendsSelection, book: FigureBook, locale: Locale) -> TrendsDrawing {
        if let held, held.selection == selection, held.today == book.today, held.uses == book.days.uses.count { return held.drawing }
        let drawing = TrendsDrawing.make(selection, book: book, locale: locale)
        held = (selection, book.today, book.days.uses.count, drawing)
        return drawing
    }
}
