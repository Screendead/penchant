import Foundation
import Testing
import Wire

@Suite struct ScreenTimeTests {
    /// Days in UTC, so the expected keys hold on any Mac.
    private func day(_ ms: Int64) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date(timeIntervalSince1970: Double(ms) / 1000))
    }

    private let noon: Int64 = 1_766_145_600_000  // 2025-12-19T12:00:00Z

    @Test func eventNamesRoundTripAndRefuseOthers() {
        for step in ScreenLadder.steps { #expect(ScreenLadder.step(event: ScreenLadder.event(step)) == step) }
        #expect(ScreenLadder.step(event: "step.45") == nil)
        #expect(ScreenLadder.step(event: "threshold.15") == nil)
    }

    @Test func crossingsFoldIntoDaysOnceEachEarliestKept() {
        let crossings = [
            ScreenCrossing(step: 30, atMs: noon + 60_000),
            ScreenCrossing(step: 15, atMs: noon),
            ScreenCrossing(step: 15, atMs: noon + 3_600_000),
            ScreenCrossing(step: 45, atMs: noon),
            ScreenCrossing(step: 60, atMs: noon + 13 * 3_600_000),
        ]
        let days = ScreenDays().adding(crossings, dayOf: day)
        #expect(days.days.count == 2)
        #expect(days.days["2025-12-19"] == ScreenDay(steps: [ScreenStep(step: 15, at: noon), ScreenStep(step: 30, at: noon + 60_000)]))
        #expect(days.days["2025-12-20"]?.top == 60)
        #expect(days.adding(crossings, dayOf: day) == days)
    }

    @Test func sealedShapeIsTheProposedOne() throws {
        let day = ScreenDay(steps: [ScreenStep(step: 15, at: 1)])
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(day)) as? [String: Any]
        #expect(json?["v"] as? Int == 1)
        #expect((json?["steps"] as? [[String: Any]])?.first?["step"] as? Int == 15)
        #expect((json?["steps"] as? [[String: Any]])?.first?["at"] as? Int == 1)
    }

    @Test func logAppendsReadsAndDrops() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        for step in [15, 30, 60] as [Int32] { ScreenCrossingLog.append(ScreenCrossing(step: step, atMs: noon), in: dir) }
        #expect(ScreenCrossingLog.read(in: dir).map(\.step) == [15, 30, 60])
        ScreenCrossingLog.drop(2, in: dir)
        #expect(ScreenCrossingLog.read(in: dir).map(\.step) == [60])
    }
}
