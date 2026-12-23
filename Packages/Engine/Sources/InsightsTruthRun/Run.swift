import Engine
import Foundation
import InsightsTruth

// insights-truth <command> [key=value ...]
//   port     the every-correlation engine against the Dart table (stage-3 section 11)
//   sweep    the model's bare scores read at several lines, beside the reference
//   null     how the model's scores stand with no link planted
// Common keys: people=100 seed=1 days=90,180,365 threads=2

@main
enum Run {
    static func main() {
        var read: [String: String] = [:]
        let arguments = CommandLine.arguments.dropFirst()
        let command = arguments.first ?? "port"
        for a in arguments.dropFirst() {
            let parts = a.split(separator: "=", maxSplits: 1).map(String.init)
            if parts.count == 2 { read[parts[0]] = parts[1] }
        }
        let options = read
        func int(_ key: String, _ fallback: Int) -> Int { options[key].flatMap(Int.init) ?? fallback }
        let people = int("people", 100)
        let seed = UInt64(int("seed", 1))
        let spans = (options["days"] ?? "90,180,365").split(separator: ",").compactMap { Int($0) }
        let threads = min(2, int("threads", 2))
        let started = Date()
        var settings = PatternSettings()
        if let v = options["hold"] { settings.holdEveryNode = v == "1" }
        if let v = options["line"].flatMap(Double.init) { settings.line = v }
        if let v = options["scores"] { settings.normalScores = v == "1" }
        if let v = options["shared"] { settings.sharedLine = v == "1" }
        if let v = options["steady"].flatMap(Int.init) { settings.steadyLooks = v }
        if let v = options["leave"].flatMap(Double.init) { settings.leaveLine = v }
        if let v = options["long"] { settings.longWindows = v == "1" }
        if let v = options["nullweight"].flatMap(Double.init) { settings.nullWeight = v }
        if let v = options["ridge"].flatMap(Double.init) { settings.ridge = v }
        if let v = options["floor"].flatMap(Double.init) { settings.floorShare = v }

        switch command {
        case "port":
            let run = runHarness(engines: [everythingEngine, nothingEngine], reference: everythingEngine, days: spans, people: people, firstSeed: seed, threads: threads)
            print(truthTable(run))
        case "sweep":
            let family = sweepFamily(settings, scores: [3.0, 3.2, 3.4], rates: [0.05, 0.1, 0.2, 0.3, 0.4, 0.5], steps: [0.05, 0.08, 0.1])
            let run = runHarness(engines: [everythingEngine], reference: everythingEngine, days: spans, people: people, firstSeed: seed, threads: threads, families: [family])
            print(gateLines(run))
        case "grid":
            let lines = (options["lines"] ?? "0.1,0.2,0.3,0.4").split(separator: ",").compactMap { Double($0) }
            let floors = (options["floors"] ?? "0,0.25,0.5").split(separator: ",").compactMap { Double($0) }
            let run = runHarness(engines: [everythingEngine], reference: everythingEngine, days: spans, people: people, firstSeed: seed, threads: threads, families: [gridFamily(settings, lines: lines, floors: floors)])
            print(gateLines(run))
        case "null":
            for span in spans {
                print(nullScores(people: people, firstSeed: seed, days: span, settings: settings, threads: threads))
                print(nullScores(people: people, firstSeed: seed, days: span, settings: settings, threads: threads, second: true))
            }
        case "planted":
            for span in spans { print(plantedScores(people: people, firstSeed: seed, days: span, links: TruthLinks.wide, settings: settings, threads: threads)) }
        case "gates":
            // The acceptance table: the model beside the reference, then the second generator.
            // With `floors=0.25,0.5` the same people are read at each floor in the one run.
            let floors = (options["floors"] ?? "").split(separator: ",").compactMap { Double($0) }
            let models = floors.isEmpty ? [modelEngine(settings)] : floors.map { f in modelEngine(name: "The model, floor \(f)", settings.with { $0.floorShare = f }) }
            let run = runHarness(engines: models + [everythingEngine], reference: everythingEngine, days: spans, people: people, firstSeed: seed, threads: threads)
            print(truthTable(run))
            print(gateLines(run))
            for (name, share, per) in secondGeneratorRun(engines: models, people: int("second", 400), firstSeed: seed, threads: threads) {
                print("Second generator, \(int("second", 400)) people with no link: \(name) shows \(share.withCount) anything, \(String(format: "%.3f", per)) findings a person")
            }
        case "other":
            let slow = options["slow"] == "1"
            // Links the model was never tuned on: twelve other pairs for each person, and a person built differently.
            let random = runHarness(engines: [modelEngine(settings), everythingEngine], reference: everythingEngine, days: spans, people: people, firstSeed: seed, threads: threads, linksFor: { TruthLinks.random(seed: $0, slow: slow) })
            print("Other links for each person:\n" + gateLines(random))
            let changed = runHarness(engines: [modelEngine(settings), everythingEngine], reference: everythingEngine, days: spans, people: people, firstSeed: seed, threads: threads, spec: {
                var s = $0
                s.weekend = [5, 6]
                s.spellDays = 9
                s.checkInsPerDay = 4
                s.healthMissing = 0.25
                s.carry = s.carry.mapValues { min(0.97, $0 + 0.15) }
                return s
            }, linksFor: { TruthLinks.random(seed: $0 &+ 5_000_000, slow: slow) })
            print("Other links, a Saturday and Sunday weekend, shorter spells, four prompts a day, more Health gaps, more carry-over:\n" + gateLines(changed))
        case "owed":
            for span in spans {
                print(coverage(people: people, firstSeed: seed, days: span, links: TruthLinks.wide, settings: settings, threads: threads))
                print(flicker(people: people, firstSeed: seed, days: span, links: TruthLinks.wide, settings: settings, threads: threads))
                print(futureWindows(people: people, firstSeed: seed, days: span, links: TruthLinks.wide, settings: settings, threads: threads))
            }
        case "speed":
            let input = heavyPerson(entries: int("entries", 10_000))
            let clock = ContinuousClock()
            var found = 0
            let model = clock.measure { found = PatternModel.run(input, settings: settings).shown.count }
            var patterns = 0
            let report = clock.measure { patterns = InsightsEngine.report(input).patterns.count }
            print("365 days, \(input.journal.uses.count) entries, one thread: the model \(model) (\(found) shown), the whole report \(report) (\(patterns) patterns)")
        case "words":
            let input = truthPerson(seed: UInt64(seed), salt: UInt64(365), TruthSpec(days: 365, links: TruthLinks.wide)).input
            let found = Patterns.find(input, settings: settings)
            for p in found.patterns { print("\(p.grade.rawValue): \(p.text)  [\(p.figures ?? "")]") }
            for r in found.notClear { print("not clear: \(r.text)") }
            print(Patterns.sentenceTable())
        default:
            print("unknown command \(command)")
        }
        FileHandle.standardError.write("\(String(format: "%.1f", Date().timeIntervalSince(started))) s\n".data(using: .utf8)!)
    }
}
