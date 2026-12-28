import Foundation
import Store

public struct TriggerShares: Hashable, Sendable {
    /// The area a free-text trigger counts under.
    public static let ownWordsArea = "~own"
    /// The areas past `maxAreas`, merged.
    public static let otherArea = "~other"

    /// Most tagged first; `otherArea`, if present, last.
    public let areas: [String]
    /// Uses with any trigger, per bucket.
    public let tagged: [Int]
    /// Per bucket, each area's share of its tagged uses, in `areas`' order; summing to 1 where any are tagged.
    public let shares: [[Double]]
    /// Each area's share over the whole range.
    public let overall: [Double]

    public static func areaLabel(_ area: String) -> String {
        switch area {
        case ownWordsArea: "Own words"
        case otherArea: "Other"
        default: TriggerTree.labels(area)?.count == 1 ? TriggerTree.labels(area)![0] : area
        }
    }

    /// The top-level areas of one use, in first-seen order: each tree path's root, and `ownWordsArea` for free text.
    public static func areas(of triggers: [String]) -> [String] {
        var seen: [String] = []
        for t in triggers {
            let area = TriggerTree.isFreeText(t)
                ? ownWordsArea
                : String(t.split(separator: TriggerTree.separator, omittingEmptySubsequences: false)[0])
            if !seen.contains(area) { seen.append(area) }
        }
        return seen
    }
}

extension Figures {
    /// Which areas a habit's tagged uses fall in, bucket by bucket. A use tagged in several areas counts an equal part
    /// towards each. Past `maxAreas`, the least tagged merge into `otherArea`.
    public func triggerShares(_ range: UsageRange, _ uses: [HabitUse], maxAreas: Int = 4) -> TriggerShares {
        let n = range.bucketCount
        var tagged = [Int](repeating: 0, count: n)
        // Ordered pairs, not dictionaries: the merged area's sums must run in Dart's insertion order to match.
        var weights = [[(String, Double)]](repeating: [], count: n)
        var totals: [(String, Double)] = []
        func add(_ list: inout [(String, Double)], _ key: String, _ w: Double) {
            if let i = list.firstIndex(where: { $0.0 == key }) { list[i].1 += w } else { list.append((key, w)) }
        }
        for use in uses {
            let areas = TriggerShares.areas(of: use.triggers)
            guard !areas.isEmpty, let b = range.bucket(of: dayModel.day(of: use, counting: counting)) else { continue }
            tagged[b] += 1
            for area in areas {
                let w = 1 / Double(areas.count)
                add(&weights[b], area, w)
                add(&totals, area, w)
            }
        }
        let weightOf = Dictionary(uniqueKeysWithValues: totals)
        let ranked = totals.map(\.0).sorted { a, b in
            weightOf[a]! != weightOf[b]! ? weightOf[a]! > weightOf[b]! : utf16Less(a, b)
        }
        let areas = ranked.count <= maxAreas ? ranked : Array(ranked.prefix(maxAreas - 1)) + [TriggerShares.otherArea]
        let kept = Set(areas)
        func key(_ area: String) -> String { kept.contains(area) ? area : TriggerShares.otherArea }
        func sum(_ list: [(String, Double)], _ area: String) -> Double {
            list.filter { key($0.0) == area }.reduce(0) { $0 + $1.1 }
        }
        let all = tagged.reduce(0, +)
        return TriggerShares(
            areas: areas,
            tagged: tagged,
            shares: (0..<n).map { i in
                areas.map { tagged[i] == 0 ? 0 : sum(weights[i], $0) / Double(tagged[i]) }
            },
            overall: areas.map { all == 0 ? 0 : sum(totals, $0) / Double(all) })
    }
}
