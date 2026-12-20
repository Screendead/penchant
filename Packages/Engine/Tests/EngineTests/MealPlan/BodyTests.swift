import Foundation
import Testing

@testable import Engine
import Store

// fixtures/known-answers/35-weight-trend.json against master's `weight_trend.dart` and `body_fat.dart`.

private let url = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("fixtures/known-answers/35-weight-trend.json")

private let zone = TimeZone(identifier: "Europe/London")!

private func cases(_ part: String) throws -> [JSONObject] {
    guard case .object(let top) = try JSON.decode(Data(contentsOf: url)), case .array(let all)? = top["cases"] else {
        throw CocoaError(.fileReadCorruptFile)
    }
    return all.compactMap(\.object).filter { $0["part"]?.string == part }
}

private func weighIn(atMs: Int64, kg: Double, waist: Double? = nil, neck: Double? = nil, hips: Double? = nil) -> WeighIn {
    var o = JSONObject(["v": .int(1), "at": .int(atMs), "kg": .double(kg)])
    if let waist { o["waistCm"] = .double(waist) }
    if let neck { o["neckCm"] = .double(neck) }
    if let hips { o["hipsCm"] = .double(hips) }
    return WeighIn.read(o)!
}

@Suite struct BodyTests {
    @Test func aWeekApartTheTrendMovesHalfWay() {
        let week: Int64 = 7 * 24 * 3600 * 1000
        let trend = WeightTrend.trend([WeightPoint(atMs: 0, kg: 80), WeightPoint(atMs: week, kg: 82), WeightPoint(atMs: week, kg: 90)])
        #expect(trend.count == 3)
        #expect(trend[0] == 80)
        #expect(abs(trend[1] - 81) < 1e-9)
        #expect(abs(trend[2] - 81) < 1e-9)
    }

    @Test func theNavyFormulaMatchesDart() throws {
        let all = try cases("navy")
        #expect(all.count == 10)
        for c in all {
            let name = c["name"]!.string!
            let w = weighIn(atMs: 0, kg: 80, waist: c["waistCm"]?.number, neck: c["neckCm"]?.number, hips: c["hipsCm"]?.number)
            let sex: NavySex = c["sex"]?.string == "male" ? .male : .female
            let pct = WeightTrend.bodyFat(w, sex: sex, heightCm: c["heightCm"]!.number!)
            #expect(pct == c["pct"]?.number, "\(name) \(String(describing: pct))")
        }
    }

    @Test func theSeriesAndTrendMatchDart() throws {
        let all = try cases("series")
        #expect(all.count == 4)
        for c in all {
            let name = c["name"]!.string!
            let weighIns = c["weighIns"]!.array!.compactMap(\.object).map {
                weighIn(atMs: Int64($0["atMs"]!.number!), kg: $0["kg"]!.number!)
            }
            let health = c["healthDays"]!.array!.compactMap(\.object).map {
                (day: DayKey(parsing: $0["day"]!.string!)!, kg: $0["kg"]!.number!)
            }
            let series = WeightTrend.series(weighIns, healthDays: health, zone: zone)
            let want = c["series"]!.array!.compactMap(\.object)
            #expect(series.map(\.atMs) == want.map { Int64($0["atMs"]!.number!) }, "\(name) times")
            #expect(series.map(\.kg) == want.map { $0["kg"]!.number! }, "\(name) kg")
            #expect(series.map(\.fromHealth) == want.map { $0["health"] == .bool(true) }, "\(name) health")
            #expect(WeightTrend.trend(series) == (c["trend"]?.array ?? []).compactMap(\.number), "\(name) trend")
        }
    }

    @Test func noSexAnswerGivesNoFormula() {
        #expect(NavySex.of(CoachState.Intake()) == nil)
    }
}
