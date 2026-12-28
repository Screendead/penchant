import CoachPhone
import XCTest

@testable import Penchant

/// Which counted answers are drawn, and that a value lands on its own day whatever order the query gave.
final class AnswerChartTests: XCTestCase {
    func testAValueAMonthIsDrawnInTimeOrder() throws {
        let table = QueryTable(columns: ["month", "total"], rows: [[.text("2026-12"), .int(4)], [.text("2026-10"), .real(2.5)], [.text("2026-11"), .null]])
        let chart = try XCTUnwrap(AnswerChart.of(table, named: false))
        XCTAssertEqual(chart.across, .month)
        XCTAssertEqual(chart.points, ["2026-10", "2026-11", "2026-12"])
        XCTAssertEqual(chart.series.map(\.values), [[2.5, nil, 4]])
    }

    func testARowAHabitAWeekdayIsALineEach() throws {
        let table = QueryTable(
            columns: ["weekday", "habit", "n"],
            rows: [[.int(5), .text("Wine"), .int(9)], [.int(1), .text("Wine"), .int(2)], [.int(1), .text("Coffee"), .int(3)]])
        let chart = try XCTUnwrap(AnswerChart.of(table, named: false))
        XCTAssertEqual(chart.points, ["1", "5"])
        XCTAssertEqual(chart.series.map(\.name), ["Wine", "Coffee"])
        XCTAssertEqual(chart.series.map(\.values), [[2, 9], [3, nil]])
    }

    func testAListOfEntriesOrNotesStaysATable() {
        let entries = QueryTable(columns: ["day", "note"], rows: [[.text("2026-12-01"), .text("a")], [.text("2026-12-02"), .text("b")]])
        XCTAssertNil(AnswerChart.of(entries, named: true))
        let twice = QueryTable(columns: ["day", "n"], rows: [[.text("2026-12-01"), .int(1)], [.text("2026-12-01"), .int(2)], [.text("2026-12-02"), .int(2)]])
        XCTAssertNil(AnswerChart.of(twice, named: true))
        let foods = QueryTable(columns: ["name", "n"], rows: [[.text("Egg"), .int(1)], [.text("Oats"), .int(2)]])
        XCTAssertNil(AnswerChart.of(foods, named: false))
        XCTAssertNotNil(AnswerChart.of(foods, named: true))
    }
}
