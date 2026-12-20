import Foundation
import Testing
import Engine
import EngineTruth

// The model's gates (`docs/design/mood/stage-3.md` section 10) and its null simulations
// (`docs/rebuild/plan/insights-and-models.md` sections 4 and 12). Minutes of work, so it runs only in the scheduled
// calibration job, which sets CALIBRATION; a per-PR `swift test` compiles it and skips it. Run it optimised:
//
//     CALIBRATION=full swift test -c release --filter CalibrationTests
//
// CALIBRATION=small runs one small scenario and prints its figures without judging them.

let calibration = ProcessInfo.processInfo.environment["CALIBRATION"]
let full = calibration == "full"
let people = full ? TruthHarness.gatePeople : 40
let spans = full ? [90, 180, 365] : [180]

@Suite(.enabled(if: calibration != nil), .serialized)
struct Calibration {
    @Test func plantedLinksAreFoundAndLittleElseIsShown() {
        let readings: [TruthEngine] = [
            .model, .modelWithoutFloor, .model(floor: true, line: 0.10), .model(floor: false, line: 0.10),
            .model(floor: false, line: 0.20), .nothing,
        ]
        let started = ContinuousClock.now
        let run = TruthHarness.run(engines: readings, days: spans, people: people, links: Truth.wide)
        print(run.table)
        print("\(people) people a scenario, \(ContinuousClock.now - started)")
        for days in spans {
            let failed = run.failures("The model", days: days)
            print("The model at \(days) days: \(failed.isEmpty ? "every gate met" : failed.joined(separator: "; "))")
            if full { #expect(failed.isEmpty, "\(days) days: \(failed)") }
        }
    }

    /// No link anywhere: a pair's score falls under 0.05 about one time in twenty, and at most one person in ten
    /// is shown anything. The bound allows the share's own sampling error at this many people, as stage 2's did.
    @Test(arguments: [false, true]) func withNoLinkTheFalseAlarmLineHolds(harsh: Bool) {
        for days in spans {
            var spec = TruthSpec(days: days)
            spec.harsh = harsh
            let figures = TruthHarness.nullRun(people: full ? 400 : people, spec: spec)
            report(harsh ? "harsh person" : "plain person", days, figures)
            if full { judge(figures) }
        }
    }

    /// Self-logged moods join the mood nodes only once this holds with people who log more on bad days and after
    /// a heavy evening (`LinkModel.selfLoggedMoodsCount`).
    @Test func selfLoggedMoodsHoldTheLineWhenLoggedMoreOnBadDays() {
        for days in spans {
            var spec = TruthSpec(days: days)
            spec.selfLogsWhenLow = 0.7
            spec.selfLogsAfterHeavyEvening = 0.5
            spec.answered = 0.3
            let figures = TruthHarness.nullRun(people: full ? 400 : people, spec: spec, selfLoggedMoods: true)
            report("self-logged moods", days, figures)
            if full { judge(figures) }
        }
    }

    /// A year of data within the budget, on this machine; the iPhone run is recorded apart.
    @Test func aYearFitsTheBudget() {
        let person = Truth.person(seed: 1, TruthSpec(days: 365, links: Truth.wide))
        let started = ContinuousClock.now
        let run = LinkModel.fit(person.input)
        let spent = ContinuousClock.now - started
        print("365 days, \(run.links.count) pairs: \(spent)")
        #expect(!run.abandoned)
        if full { #expect(spent < .seconds(3)) }
    }

    func report(_ name: String, _ days: Int, _ f: NullFigures) {
        let under = String(format: "%.1f%%", 100 * f.shareUnderFive)
        let any = String(format: "%.1f%%", 100 * f.shareShownAny)
        print("No link, \(name), \(days) days, \(f.people) people: \(f.scores) scores, \(under) under 0.05; shown any \(any) (\(f.shown) links); \(String(format: "%.0f", f.seconds)) s")
    }

    func judge(_ f: NullFigures) {
        let scoreError = (0.05 * 0.95 / Double(max(1, f.scores))).squareRoot()
        #expect(f.shareUnderFive <= 0.05 + 3 * scoreError + 0.01)
        #expect(f.shareShownAny <= TruthHarness.nullAnyLine)
    }
}
