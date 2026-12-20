import Foundation
import Store

// The feature table (`docs/design/mood/stage-3.md` sections 1 and 6): one value per grouped node per wake-day, as
// plainly as the streams give it, rebuilt from the input each run. A day with no value is `.nan`, never zero.

public struct ModelTable: Sendable {
    /// At most this many of the latest days are read.
    public static let longestSpan = 365
    /// A node joins with this many days holding a value.
    static let fewestValues = 14

    public let days: [DayKey]
    /// In a fixed order, so a run repeats.
    public let nodes: [LinkNode]
    /// In the node's own units; `.nan` where the day has none.
    public let values: [LinkNode: [Double]]
    /// Where in the wake-day a node sits: last night 0, the morning 1, the day 2, the evening 3.
    public let phase: [LinkNode: Int]
    public let drawnMoods: Int
    public let selfLoggedMoods: Int

    public init(
        _ input: InsightsInput, selfLoggedMoods countSelfLogged: Bool = LinkModel.selfLoggedMoodsCount,
        screenTime comparesScreenTime: Bool = LinkModel.comparesScreenTime
    ) {
        let had = LinkModel.days(of: input)
        let span = min(had, Self.longestSpan)
        let first = input.today.adding(days: 1 - span)
        let days = (0..<span).map { first.adding(days: $0) }
        let zone = input.journal.dayModel
        func index(_ day: DayKey) -> Int? {
            let i = first.days(to: day)
            return i >= 0 && i < span ? i : nil
        }
        func index(_ at: Date) -> Int? { index(zone.lateDay(of: at)) }
        let empty = [Double](repeating: .nan, count: span)
        var values: [LinkNode: [Double]] = [:]
        var phase: [LinkNode: Int] = [:]
        var order: [LinkNode] = []
        func add(_ node: LinkNode, _ column: [Double], phase p: Int) {
            guard had >= (node.fromDays == LinkModel.showsFromDays ? LinkModel.fitsFromDays : node.fromDays) else { return }
            let held = column.filter { $0.isFinite }
            guard held.count >= Self.fewestValues, Algebra.spread(held) > 0 else { return }
            values[node] = column
            phase[node] = p
            order.append(node)
        }
        /// Sums or means of what each day holds.
        func byDay(_ items: [(Int?, Double?)], mean: Bool = false) -> [Double] {
            var sum = [Double](repeating: 0, count: span)
            var count = [Int](repeating: 0, count: span)
            for (i, v) in items {
                guard let i, let v else { continue }
                sum[i] += v
                count[i] += 1
            }
            return (0..<span).map { count[$0] == 0 ? .nan : (mean ? sum[$0] / Double(count[$0]) : sum[$0]) }
        }

        if let health = input.health {
            func measure(_ m: HealthMeasure) -> [Double] { byDay(health.map { (index($0.day), $0.values[m]) }) }
            add(.sleepAmount, measure(.sleepAsleep), phase: 0)
            add(.sleepTiming, measure(.sleepOnset), phase: 0)
            let recovery = Self.together([(measure(.hrv), 1), (measure(.restingHeartRate), -1), (measure(.respiratoryRate), -1)])
            add(.recovery, recovery, phase: 0)
            add(.movement, Self.together([(measure(.stepCount), 1), (measure(.activeEnergy), 1)]), phase: 2)
        }
        add(.weightTrend, byDay(input.weights.map { (index($0.at), $0.kg) }, mean: true), phase: 1)

        let ownMeals = input.meals.filter { $0.countsAs == nil }
        let fed = byDay(input.meals.map { (index($0.at), 0) })
        func nutrient(_ value: (MealMoment) -> Double?) -> [Double] {
            let sums = byDay(ownMeals.map { (index($0.at), value($0) ?? 0) })
            return (0..<span).map { i -> Double in
                guard fed[i].isFinite else { return .nan }
                return sums[i].isFinite ? sums[i] : 0
            }
        }
        var caffeine = nutrient { $0.caffeineMg }
        for use in input.journal.uses {
            guard let mg = use.caffeineMg, let i = index(use.at), caffeine[i].isFinite else { continue }
            caffeine[i] += mg * use.measure
        }
        add(.caffeine, caffeine, phase: 1)

        var ranked: [(id: String, uses: [HabitUse])] = []
        for habit in input.journal.habits where !habit.archived {
            let uses: [HabitUse] = input.journal.uses(of: habit.id).filter { index($0.at) != nil }
            if !uses.isEmpty { ranked.append((habit.id, uses)) }
        }
        ranked.sort { a, b in a.uses.count != b.uses.count ? a.uses.count > b.uses.count : a.id < b.id }
        let logged = byDay(input.journal.uses.map { (index($0.at), 0) })
        for (id, uses) in ranked.prefix(had >= 180 ? 5 : 3) {
            guard let from = input.journal.span(of: id)?.lowerBound else { continue }
            var column = empty
            for i in 0..<span where days[i] >= from {
                let total = input.journal.lateDayTotal(id, on: days[i])
                let unknown = total == 0 && Self.unknown(i, id: id, days: days, clean: input.cleanDays, logged: logged)
                column[i] = unknown ? .nan : total
            }
            let minutes: [Int] = uses.map { zone.clockMinutes(of: $0.at) }.sorted()
            let middle: Int = minutes[minutes.count / 2]
            let part: Int = middle < 660 ? 1 : (middle < 1020 ? 2 : 3)
            add(.habit(id), column, phase: part)
        }

        let drawn = input.moods.filter { $0.source == .drawn }
        // A mood logged within 30 minutes after an entry was likely logged because of the entry.
        let entryTimes = input.journal.uses.map(\.at).sorted()
        func followsAnEntry(_ at: Date) -> Bool {
            var low = 0
            var high = entryTimes.count
            while low < high {
                let mid = (low + high) / 2
                if entryTimes[mid] <= at { low = mid + 1 } else { high = mid }
            }
            return low > 0 && at.timeIntervalSince(entryTimes[low - 1]) <= 30 * 60
        }
        let chosen = countSelfLogged ? input.moods.filter { $0.source == .selfLogged && !followsAnEntry($0.at) } : []
        let state = input.health.map { h in byDay(h.map { (index($0.day), $0.values[.stateOfMind]) }) } ?? empty
        func mood(_ value: (MoodMoment) -> Double, second: [Double]) -> [Double] {
            let first = Self.dayMeans(drawn, value, zone: zone, index: index, span: span)
            let own = Self.dayMeans(chosen, value, zone: zone, index: index, span: span)
            return Self.routes(Self.routes(first, own), second)
        }
        add(.moodPleasantness, mood({ $0.pleasantness }, second: state), phase: 2)
        add(.moodEnergy, mood({ $0.energy }, second: empty), phase: 2)

        let efforts: [(Int?, Double?)] = input.sessions.map { s in
            let effort: Double = s.state == .skipped ? 6 : (s.effort ?? 13)
            return (index(s.day), effort)
        }
        add(.training, byDay(efforts, mean: true), phase: 2)
        add(.eatingEnergy, byDay(input.meals.map { (index($0.at), $0.kcal) }), phase: 2)
        var lastMeal = empty
        // A meal logged with no time of day says nothing about when the day's eating ended.
        for meal in input.meals where meal.timed {
            guard let i = index(meal.at) else { continue }
            let minutes = Double(zone.clockMinutes(of: meal.at))
            lastMeal[i] = lastMeal[i].isFinite ? max(lastMeal[i], minutes) : minutes
        }
        add(.eatingTiming, lastMeal, phase: 2)
        let asked: [(Int?, Double?)] = input.prompts.filter { $0.answered }.map { (index($0.at), $0.urge.map { Double($0) }) }
        let noted: [(Int?, Double?)] = input.urges.map { (index($0.at), Double($0.strength)) }
        add(.urge, byDay(asked + noted, mean: true), phase: 2)
        if let calendar = input.calendar {
            add(.load, byDay(calendar.map { (index($0.day), Double($0.busyMinutes)) }), phase: 2)
        }
        if comparesScreenTime, let screen = input.screen,
           Self.daysHeld(screen.map(\.day), through: input.today) >= LinkNode.screenTime.fromDays {
            add(.screenTime, byDay(screen.map { (index($0.day), Double($0.minutes)) }), phase: 2)
        }
        add(.alcohol, nutrient { $0.alcoholG }, phase: 3)

        self.days = days
        self.nodes = order
        self.values = values
        self.phase = phase
        self.drawnMoods = drawn.filter { index($0.at) != nil }.count
        self.selfLoggedMoods = chosen.filter { index($0.at) != nil }.count
    }

    /// Days up to today holding a value; a day recorded as none counts.
    static func daysHeld(_ days: [DayKey], through today: DayKey) -> Int {
        Set(days.filter { $0 <= today }).count
    }

    /// An unknown day drops the row: once the person has marked any day clean, a day with no entry of the habit,
    /// no clean mark for it and no entry of any habit within 3 days either side.
    static func unknown(_ i: Int, id: String, days: [DayKey], clean: [DayKey: Set<String>?], logged: [Double]) -> Bool {
        guard !clean.isEmpty else { return false }
        if let marked = clean[days[i]] {
            guard let habits = marked else { return false }
            if habits.contains(id) { return false }
        }
        for j in max(0, i - 3)...min(days.count - 1, i + 3) where logged[j].isFinite { return false }
        return true
    }

    /// Several measures as one: each in its own standard deviations, signed, and the mean of those a day holds.
    static func together(_ parts: [([Double], Double)]) -> [Double] {
        guard let span = parts.first?.0.count else { return [] }
        var sum = [Double](repeating: 0, count: span)
        var count = [Double](repeating: 0, count: span)
        for (column, sign) in parts {
            let held = column.filter { $0.isFinite }
            let sd = Algebra.spread(held)
            guard sd > 0 else { continue }
            let mean = Algebra.mean(held)
            for i in 0..<span where column[i].isFinite {
                sum[i] += sign * (column[i] - mean) / sd
                count[i] += 1
            }
        }
        return (0..<span).map { count[$0] == 0 ? .nan : sum[$0] / count[$0] }
    }

    /// One value a day with the hour of day taken out: each mood less the mean of its two-hour part of the day,
    /// so a day answered only in the evening does not read as a tired day.
    static func dayMeans(
        _ moods: [MoodMoment], _ value: (MoodMoment) -> Double, zone: DayModel, index: (Date) -> Int?, span: Int
    ) -> [Double] {
        var partSum = [Double](repeating: 0, count: 12)
        var partCount = [Double](repeating: 0, count: 12)
        let placed = moods.compactMap { m -> (Int, Int, Double)? in
            guard let i = index(m.at) else { return nil }
            return (i, zone.clockMinutes(of: m.at) / 120, value(m))
        }
        for (_, part, v) in placed {
            partSum[part] += v
            partCount[part] += 1
        }
        let all = partCount.reduce(0, +)
        let grand = all == 0 ? 0 : partSum.reduce(0, +) / all
        var sum = [Double](repeating: 0, count: span)
        var count = [Double](repeating: 0, count: span)
        for (i, part, v) in placed {
            let usual = partCount[part] >= 5 ? partSum[part] / partCount[part] : grand
            sum[i] += v - usual + grand
            count[i] += 1
        }
        return (0..<span).map { count[$0] == 0 ? .nan : sum[$0] / count[$0] }
    }

    /// Two routes to one node: the second fills the days the first lacks, less the offset between them on the
    /// days both hold.
    static func routes(_ first: [Double], _ second: [Double]) -> [Double] {
        var gap = 0.0
        var both = 0.0
        for i in first.indices where first[i].isFinite && second[i].isFinite {
            gap += second[i] - first[i]
            both += 1
        }
        let offset = both == 0 ? Algebra.mean(second.filter(\.isFinite)) - Algebra.mean(first.filter(\.isFinite)) : gap / both
        let shift = first.contains { $0.isFinite } ? offset : 0
        return first.indices.map { first[$0].isFinite ? first[$0] : second[$0] - shift }
    }
}
