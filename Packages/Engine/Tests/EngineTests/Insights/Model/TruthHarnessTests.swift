import Foundation
import Testing
@testable import Engine
import EngineTruth
import Store

// Thirty made-up people a scenario at 90 days (a debug build fits a year far slower than the phone will): the
// harness itself is what is asserted here. The model's own gates
// are asserted only by the scheduled calibration run (`Tests/CalibrationTests`), over at least 200 people.

@Test func theHarnessScoresTheModelAndTheReferenceOnTheSamePeople() {
    let run = TruthHarness.run(engines: [.model, .modelWithoutFloor, .nothing], days: [90], people: 30)
    print(run.table)
    let reference = run.row("Every correlation", days: 90)!
    let nothing = run.row("Shows nothing", days: 90)!
    let model = run.row("The model", days: 90)!

    // The reference meets recovery by construction and fails on what it shows falsely.
    #expect(reference.recovery[0.40]!.share! > 0.3)
    #expect(reference.nullAny.share! > 0.9)
    #expect(run.failures("Every correlation", days: 90).contains { $0.hasPrefix("false share") })
    #expect(!run.failures("Every correlation", days: 90).contains { $0.hasPrefix("recovery") })
    // Showing nothing fails only on recovery.
    #expect(run.failures("Shows nothing", days: 90).allSatisfy { $0.hasPrefix("recovery") })
    #expect(nothing.nullAny.hits == 0)
    // Rendering weakens what any engine can read: planted 0.40 reads as about 0.21.
    #expect(abs(run.observed[90]![0.40]! - 0.21) < 0.06)
    #expect(run.observed[90]![0.80]! > run.observed[90]![0.25]!)
    // The model shows no more than its floor-lifted self.
    #expect(model.falseShare.of <= run.row("The model, line 0.05, floor lifted", days: 90)!.falseShare.of)
}
