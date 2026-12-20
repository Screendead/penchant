import Foundation
import Testing

@testable import Engine

@Suite struct BodyTests {
    @Test func aWeekApartTheTrendMovesHalfWay() {
        let week: Int64 = 7 * 24 * 3600 * 1000
        let trend = WeightTrend.trend([WeightPoint(atMs: 0, kg: 80), WeightPoint(atMs: week, kg: 82), WeightPoint(atMs: week, kg: 90)])
        #expect(trend.count == 3)
        #expect(trend[0] == 80)
        #expect(abs(trend[1] - 81) < 1e-9)
        #expect(abs(trend[2] - 81) < 1e-9)
    }
}
