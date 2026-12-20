import Foundation
import Testing
import Engine
import EngineTruth

// Why a planted link is missed: what each one scores on average, the false sign rate the shrinkage gives it and how
// often the floor refuses it. Printed beside the gates, judged by nobody.

extension Calibration {
    @Test func whatThePlantedLinksScore() {
        for days in spans {
            var sums: [Int: (score: Double, rate: Double, floored: Double, count: Double)] = [:]
            var otherSquares = 0.0
            var others = 0.0
            for p in 0..<60 {
                let person = Truth.person(seed: UInt64(900 + p), TruthSpec(days: days, links: Truth.wide))
                for link in LinkModel.fit(person.input).links where !link.failed.contains(.days) {
                    guard let i = Truth.wide.firstIndex(where: { $0.source == link.source && $0.target == link.target }) else {
                        otherSquares += link.score * link.score
                        others += 1
                        continue
                    }
                    var held = sums[i] ?? (0, 0, 0, 0)
                    held.score += link.score * Double(Truth.wide[i].sign)
                    held.rate += link.falseSignRate
                    held.floored += link.failed.contains(.floor) ? 1 : 0
                    held.count += 1
                    sums[i] = held
                }
            }
            print("\(days) days, 60 people: pairs with nothing planted score with spread \(String(format: "%.2f", (otherSquares / max(1, others)).squareRoot()))")
            for i in sums.keys.sorted() {
                let held = sums[i]!
                let link = Truth.wide[i]
                let score = String(format: "%.2f", held.score / held.count)
                let rate = String(format: "%.2f", held.rate / held.count)
                let floored = String(format: "%.0f%%", 100 * held.floored / held.count)
                print("  \(Truth.name(link.source)) > \(Truth.name(link.target)) at \(link.strength): mean score \(score), mean false sign rate \(rate), under the floor \(floored)")
            }
        }
    }
}
