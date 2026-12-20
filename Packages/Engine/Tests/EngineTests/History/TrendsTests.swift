import Foundation
import Testing
import Engine
import Store

// Trends' selection and the chart spec are one thing in two shapes: a coach chart's tap must open Trends on what
// the card drew, and the kept selection must survive a launch.

private let today = DayKey(year: 2026, month: 12, day: 20)!

@Test func aSelectionDrawsAsOneSpecAndComesBackFromIt() throws {
    var selection = TrendsSelection(habit: "wine")
    selection.range = .year
    selection.bucket = .week
    selection.compared = ["beer", "cider", "gin", "rum"]
    selection.mood = true
    let spec = selection.spec
    #expect(spec.series.map(\.id) == ["wine", "beer", "cider", "gin"])
    #expect(spec.rangeDays == 365 && spec.bucket == .week && spec.compare?.kind == .mood && spec.line)
    let back = try #require(TrendsSelection(spec, today: today))
    #expect(back.subject == selection.subject && back.range == .year && back.bucket == .week && back.mood)
    #expect(back.compared == ["beer", "cider", "gin"])

    let wire = try JSONDecoder().decode(ChartSpec.self, from: JSONEncoder().encode(spec))
    #expect(wire.bucket == .week)
    let kept = try JSONDecoder().decode(TrendsSelection.self, from: JSONEncoder().encode(selection))
    #expect(kept == selection)
}

@Test func spendAndUnitsDrawNoComparedSeries() {
    var selection = TrendsSelection(subject: .init(.habit, id: "wine", measure: .spend))
    selection.compared = ["beer"]
    selection.weight = true
    #expect(selection.spec.series.count == 1 && selection.spec.compare == nil)
}
