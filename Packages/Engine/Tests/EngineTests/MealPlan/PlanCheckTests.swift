import Foundation
import Store
import Testing

@testable import Engine

@Suite struct PlanCheckTests {
    @Test func nothingIsSavedUncheckedBeforeThePortIsWritten() {
        let plan = PlanFixtures.plan(dinners: [("2026-12-10", "Salmon traybake")])
        let input = PlanCheckInput(now: Date(timeIntervalSince1970: 1_796_893_920), zone: TimeZone(identifier: "Europe/London")!)
        #expect(PlanCheck.refusal(plan, input)?.code == PlanCheck.notPorted)
    }
}
