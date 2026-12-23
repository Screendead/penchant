import Engine
import Foundation
import Store

// The streams as one value per node per day, read as plainly as they come: what the every-correlation engine tests,
// and what the harness measures a planted link's strength on once rendering has had its say. Days are counted from
// the first day of the input.

private let epochDay = DayKey(year: 1970, month: 1, day: 1)!

func dayIndex(_ day: DayKey) -> Int { epochDay.days(to: day) }

/// The fewest logs at drawn moments before their time of day is taken out of them.
let minClockLogs = 30

/// `values`, one for each of `minutes`, less what they usually are at that time of day beyond their level.
func lessClock(_ minutes: [Int], _ values: [Double]) -> [Double] {
    guard values.count >= minClockLogs else { return values }
    let clock = minutes.map { Double($0 - 780) / 360 }
    var rows: [Double] = []
    for u in clock { rows += [1, u, u * u] }
    guard let fit = Numbers.leastSquares(rows: rows, columns: 3, y: values) else { return values }
    func curve(_ u: Double) -> Double { fit[1] * u + fit[2] * u * u }
    let level = Numbers.mean(clock.map(curve))
    return (0..<values.count).map { values[$0] - curve(clock[$0]) + level }
}

public typealias DayTable = [String: [Int: Double]]

public func observedDays(_ input: InsightsInput, days: Int) -> DayTable {
    let zone = input.journal.dayModel
    let last = dayIndex(input.today)
    let first = last - days + 1
    var table: DayTable = [:]
    func summed(_ values: [(Int, Double?)], average: Bool = false) -> [Int: Double] {
        var by: [Int: [Double]] = [:]
        for (day, v) in values { if let v { by[day, default: []].append(v) } }
        return by.mapValues { average ? Numbers.mean($0) : $0.reduce(0, +) }
    }
    for id in input.journal.habitIDs {
        var series: [Int: Double] = [:]
        for d in first...last { series[d] = 0 }
        for use in input.journal.uses where use.habitID == id && use.measure > 0 {
            let d = dayIndex(zone.day(of: use))
            if series[d] != nil { series[d]! += use.measure }
        }
        table[TruthNode.habit(id)] = series
    }
    let drawn = input.moods.filter { m in
        guard let p = m.drawnAt, m.pleasantness != nil, m.energy != nil else { return false }
        let late = m.at.timeIntervalSince(p)
        return late >= 0 && late <= 3600 && dayIndex(zone.day(containing: m.at)) <= last
    }
    let minutes = drawn.map { zone.clockMinutes(of: $0.at) }
    let moodDay = drawn.map { dayIndex(zone.day(containing: $0.at)) }
    let valence = lessClock(minutes, drawn.map { $0.pleasantness! })
    let energy = lessClock(minutes, drawn.map { $0.energy! })
    table[TruthNode.valence] = summed(zip(moodDay, valence).map { ($0, $1) }, average: true)
    table[TruthNode.energy] = summed(zip(moodDay, energy).map { ($0, $1) }, average: true)
    let health = input.health ?? []
    table[TruthNode.sleep] = summed(health.map { (dayIndex($0.day), $0.sleepMinutes) })
    table[TruthNode.recovery] = summed(health.map { (dayIndex($0.day), $0.hrv) })
    table[TruthNode.movement] = summed(health.map { (dayIndex($0.day), $0.steps) })
    let mealDay = input.meals.map { dayIndex(zone.day(containing: $0.at)) }
    table[TruthNode.eating] = summed(zip(mealDay, input.meals).map { ($0, $1.kcal) })
    table[TruthNode.caffeine] = summed(zip(mealDay, input.meals).map { ($0, $1.caffeineMg ?? 0) })
    var alcohol: [Int: Double] = [:]
    for d in mealDay { alcohol[d] = 0 }
    alcohol.merge(summed(zip(mealDay, input.meals).filter { $1.countsAs == nil }.map { ($0, $1.alcoholG) })) { $1 }
    table[TruthNode.alcohol] = alcohol
    table[TruthNode.training] = summed(input.sessions.map { (dayIndex($0.day), Double($0.effort ?? 6)) }, average: true)
    table[TruthNode.weight] = summed(input.weights.map { (dayIndex(zone.day(containing: $0.at)), $0.kg) }, average: true)
    table[TruthNode.urge] = summed(input.checkIns.map { (dayIndex(zone.day(containing: $0.at)), Double($0.strength)) }, average: true)
    return table
}

/// How strong `link` reads in the rendered streams: the partial correlation of the source's window with the target's
/// day, both with the target's day before held fixed. Nil when under 20 days hold all three.
public func observedStrength(_ link: PlantedLink, table: DayTable) -> Double? {
    guard let source = table[link.source], let target = table[link.target] else { return nil }
    let back: [Int] = switch link.lag {
    case .sameDay: [0]
    case .previousDay: [1]
    case .threeDays: [1, 2, 3]
    case .week: Array(1...7)
    }
    var y: [Double] = [], x: [Double] = [], held: [Double] = []
    for (day, value) in target {
        let got = back.compactMap { source[day - $0] }
        guard let before = target[day - 1], !got.isEmpty else { continue }
        y.append(value)
        x.append(Numbers.mean(got))
        held.append(before)
    }
    guard y.count >= 20 else { return nil }
    func residual(_ v: [Double]) -> [Double]? {
        var rows: [Double] = []
        for h in held { rows += [1, h] }
        guard let fit = Numbers.leastSquares(rows: rows, columns: 2, y: v) else { return nil }
        return (0..<v.count).map { v[$0] - fit[0] - fit[1] * held[$0] }
    }
    guard let ry = residual(y), let rx = residual(x) else { return nil }
    let r = Numbers.correlation(rx, ry)
    return r.isNaN ? nil : r * Double(link.sign)
}
