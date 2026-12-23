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
        if let v = options["floor"].flatMap(Double.init) { settings.floorShare = v }

        switch command {
        case "port":
            let run = runHarness(engines: [everythingEngine, nothingEngine], reference: everythingEngine, days: spans, people: people, firstSeed: seed, threads: threads)
            print(truthTable(run))
        case "sweep":
            let family = sweepFamily(settings, scores: [2.6, 2.8, 3.0, 3.2, 3.4, 3.6], rates: [0.01, 0.02, 0.05, 0.1, 0.2, 0.3])
            let run = runHarness(engines: [everythingEngine], reference: everythingEngine, days: spans, people: people, firstSeed: seed, threads: threads, families: [family])
            print(truthTable(run))
        case "null":
            for span in spans {
                print(nullScores(people: people, firstSeed: seed, days: span, settings: settings, threads: threads))
                print(nullScores(people: people, firstSeed: seed, days: span, settings: settings, threads: threads, second: true))
            }
        default:
            print("unknown command \(command)")
        }
        FileHandle.standardError.write("\(String(format: "%.1f", Date().timeIntervalSince(started))) s\n".data(using: .utf8)!)
    }
}
