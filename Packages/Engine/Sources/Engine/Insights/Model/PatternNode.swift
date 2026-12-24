import Foundation
import Store

/// One part of a person's life the model sets against the others (docs/design/mood/stage-3.md section 1).
public enum PatternNode: Hashable, Sendable {
    case sleep, recovery, movement, training, eating, caffeine, alcohol, pleasantness, energy, weight
    /// An input only: never a target.
    case urge
    case habit(String)

    public var key: String {
        switch self {
        case .sleep: "sleep"
        case .recovery: "recovery"
        case .movement: "movement"
        case .training: "training"
        case .eating: "eating"
        case .caffeine: "caffeine"
        case .alcohol: "alcohol"
        case .pleasantness: "pleasantness"
        case .energy: "energy"
        case .weight: "weight"
        case .urge: "urge"
        case .habit(let id): "habit:\(id)"
        }
    }

    public init?(key: String) {
        let plain: [PatternNode] = [.sleep, .recovery, .movement, .training, .eating, .caffeine, .alcohol, .pleasantness, .energy, .weight, .urge]
        if let found = plain.first(where: { $0.key == key }) {
            self = found
        } else if key.hasPrefix("habit:") {
            self = .habit(String(key.dropFirst(6)))
        } else {
            return nil
        }
    }
}

/// When the source came, against the target's moment: earlier the same wake-day, the wake-day before, the three
/// before, the seven before.
public enum PatternLag: String, Hashable, Sendable, CaseIterable { case sameDay, dayBefore, threeDays, week }

/// One node as the model reads it: a value per wake-day, missing where nothing was recorded.
struct NodeSeries {
    let node: PatternNode
    /// One per day from the model's first day; NaN where there is none.
    var values: [Double]
    /// Where in the wake-day it sits: last night 0, morning 1, afternoon 2, evening 3.
    let phase: Int
    /// A habit or a substance, whose days without are days of none.
    let countsFromZero: Bool
    var observed: Int { values.reduce(0) { $0 + ($1.isNaN ? 0 : 1) } }
}

enum NodeDays {
    /// The answer window in which a reply still stands for the drawn moment.
    static let drawnWindow: TimeInterval = 3600
    static let minClockLogs = 30
    static let minObserved = 20

    static func phase(ofMinute minute: Double) -> Int { minute < 720 ? 1 : minute < 1080 ? 2 : 3 }

    /// Every node the input can support over its latest `maxDays`, and the day the first index stands for.
    static func build(_ input: InsightsInput, maxDays: Int = 365) -> (first: DayKey, days: Int, nodes: [NodeSeries], recoveryMilliseconds: Double?) {
        let zone = input.journal.dayModel
        let today = input.today
        var earliest = today
        func see(_ day: DayKey) { if day < earliest { earliest = day } }
        for u in input.journal.uses { see(zone.day(of: u)) }
        for m in input.moods { see(zone.lateDay(of: m.at)) }
        for m in input.meals { see(zone.lateDay(of: m.at)) }
        for s in input.sessions { see(s.day) }
        for w in input.weights { see(zone.lateDay(of: w.at)) }
        for c in input.checkIns { see(zone.lateDay(of: c.at)) }
        for h in input.health ?? [] { see(h.day) }
        let first = max(earliest, today.adding(days: 1 - maxDays))
        let days = first.days(to: today) + 1
        guard days > 0 else { return (first, 0, [], nil) }
        func index(_ day: DayKey) -> Int? {
            let i = first.days(to: day)
            return i >= 0 && i < days ? i : nil
        }
        // Minutes into the wake-day, so 01:00 sits after 23:00.
        func wakeMinute(_ at: Date) -> Double {
            let m = zone.clockMinutes(of: at)
            return Double(m < DayModel.lateNightCutoffHour * 60 ? m + 1440 : m)
        }
        func median(_ v: [Double]) -> Double? {
            guard !v.isEmpty else { return nil }
            let s = v.sorted()
            return s[s.count / 2]
        }
        let empty = [Double](repeating: .nan, count: days)
        var recoveryMilliseconds: Double?
        var nodes: [NodeSeries] = []
        func add(_ node: PatternNode, _ values: [Double], minute: Double?, phase: Int? = nil, countsFromZero: Bool = false) {
            let seen = values.filter { !$0.isNaN }
            guard seen.count >= minObserved, let lo = seen.min(), let hi = seen.max(), hi > lo else { return }
            nodes.append(NodeSeries(node: node, values: values, phase: phase ?? minute.map(Self.phase(ofMinute:)) ?? 2, countsFromZero: countsFromZero))
        }
        func means(_ pairs: [(Int, Double)]) -> [Double] {
            var sum = [Double](repeating: 0, count: days), n = [Double](repeating: 0, count: days)
            for (i, v) in pairs {
                sum[i] += v
                n[i] += 1
            }
            return (0..<days).map { n[$0] == 0 ? .nan : sum[$0] / n[$0] }
        }

        // Health: last night's sleep and recovery, the day's steps.
        if let health = input.health {
            var sleep = empty, steps = empty, hrv = empty, resting = empty
            for h in health {
                guard let i = index(h.day) else { continue }
                if let v = h.sleepMinutes { sleep[i] = v }
                if let v = h.steps { steps[i] = v }
                if let v = h.hrv { hrv[i] = v }
                if let v = h.restingRate { resting[i] = v }
            }
            add(.sleep, sleep, minute: nil, phase: 0)
            // Recovery is its measures as one: each in its own spread, a lower resting rate counting as more.
            func standard(_ v: [Double], sign: Double) -> [Double] {
                let seen = v.filter { !$0.isNaN }
                let m = Numbers.mean(seen), s = Numbers.sd(seen)
                return v.map { s > 0 ? sign * ($0 - m) / s : .nan }
            }
            let a = standard(hrv, sign: 1), b = standard(resting, sign: -1)
            let variability = Numbers.sd(hrv.filter { !$0.isNaN })
            if variability > 0 { recoveryMilliseconds = variability }
            add(.recovery, (0..<days).map { i in
                let got = [a[i], b[i]].filter { !$0.isNaN }
                return got.isEmpty ? .nan : got.reduce(0, +) / Double(got.count)
            }, minute: nil, phase: 0)
            add(.movement, steps, minute: nil, phase: 2)
        }

        // Mood and the urge at moments the app drew, their time of day taken out.
        func drawn<T>(_ all: [T], at: (T) -> Date, drawnAt: (T) -> Date?) -> [T] {
            all.filter {
                guard let d = drawnAt($0) else { return false }
                let late = at($0).timeIntervalSince(d)
                return late >= 0 && late <= drawnWindow && index(zone.lateDay(of: at($0))) != nil
            }
        }
        func lessClock(_ minutes: [Double], _ values: [Double]) -> [Double] {
            guard values.count >= minClockLogs else { return values }
            let clock = minutes.map { ($0 - 780) / 360 }
            var rows: [Double] = []
            rows.reserveCapacity(clock.count * 3)
            for u in clock { rows += [1, u, u * u] }
            guard let fit = LeastSquares(rows: rows, columns: 3, y: values)?.coefficients else { return values }
            return (0..<values.count).map { values[$0] - fit[1] * clock[$0] - fit[2] * clock[$0] * clock[$0] }
        }
        let moods = drawn(input.moods.filter { $0.pleasantness != nil && $0.energy != nil }, at: \.at, drawnAt: \.drawnAt)
        if !moods.isEmpty {
            let minutes = moods.map { wakeMinute($0.at) }
            let dayOf = moods.map { index(zone.lateDay(of: $0.at))! }
            let phase = median(minutes).map(Self.phase(ofMinute:))
            add(.pleasantness, means(Array(zip(dayOf, lessClock(minutes, moods.map { $0.pleasantness! })))), minute: nil, phase: phase)
            add(.energy, means(Array(zip(dayOf, lessClock(minutes, moods.map { $0.energy! })))), minute: nil, phase: phase)
        }
        let checkIns = drawn(input.checkIns, at: \.at, drawnAt: \.drawnAt)
        if !checkIns.isEmpty {
            let minutes = checkIns.map { wakeMinute($0.at) }
            let dayOf = checkIns.map { index(zone.lateDay(of: $0.at))! }
            add(.urge, means(Array(zip(dayOf, lessClock(minutes, checkIns.map { Double($0.strength) })))), minute: median(minutes))
        }

        // Meals: the day's energy, and caffeine and alcohol not already an entry of a habit.
        var kcal = empty, caffeine = empty, alcohol = empty
        var kcalAt: [Double] = [], caffeineAt: [Double] = [], alcoholAt: [Double] = []
        for m in input.meals {
            guard let i = index(zone.lateDay(of: m.at)) else { continue }
            let minute = wakeMinute(m.at)
            if let v = m.kcal {
                kcal[i] = (kcal[i].isNaN ? 0 : kcal[i]) + v
                kcalAt.append(minute)
            }
            // A day with a meal logged is a day whose caffeine and alcohol with meals are known.
            if caffeine[i].isNaN { caffeine[i] = 0 }
            if alcohol[i].isNaN { alcohol[i] = 0 }
            guard m.countsAs == nil else { continue }
            if let v = m.caffeineMg, v > 0 {
                caffeine[i] += v
                caffeineAt.append(minute)
            }
            if let v = m.alcoholG, v > 0 {
                alcohol[i] += v
                alcoholAt.append(minute)
            }
        }
        add(.eating, kcal, minute: median(kcalAt))
        add(.caffeine, caffeine, minute: median(caffeineAt), countsFromZero: true)
        add(.alcohol, alcohol, minute: median(alcoholAt), countsFromZero: true)

        // Training: a session's effort; one skipped is no exertion, the bottom of the scale. A day with no session
        // planned has no value.
        let sessions: [(Int, Double)] = input.sessions.compactMap { s in
            guard let i = index(s.day) else { return nil }
            if s.state == .skipped { return (i, 6) }
            return s.effort.map { (i, Double($0)) }
        }
        add(.training, means(sessions), minute: median(input.sessions.compactMap { $0.at.map(wakeMinute) }))

        let weighIns = input.weights.compactMap { w in index(zone.lateDay(of: w.at)).map { ($0, w.kg) } }
        add(.weight, means(weighIns), minute: median(input.weights.map { wakeMinute($0.at) }))

        // Habits: the most logged, each from its first use; a day without an entry is a day of none.
        var totals: [String: [Double]] = [:]
        var minutes: [String: [Double]] = [:]
        var counts: [String: Int] = [:]
        let live = Set(input.journal.habits.filter { !$0.archived }.map(\.id))
        for u in input.journal.uses where u.measure > 0 && live.contains(u.habitID) {
            guard let i = index(zone.day(of: u)) else { continue }
            if totals[u.habitID] == nil { totals[u.habitID] = [Double](repeating: 0, count: days) }
            totals[u.habitID]![i] += u.measure
            counts[u.habitID, default: 0] += 1
            if !u.caughtUp { minutes[u.habitID, default: []].append(wakeMinute(u.at)) }
        }
        let most = counts.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(days >= 180 ? 5 : 3).map(\.key).sorted()
        for id in most {
            var series = totals[id]!
            if let start = input.journal.span(of: id)?.lowerBound, let from = index(start), from > 0 {
                for i in 0..<from { series[i] = .nan }
            }
            add(.habit(id), series, minute: median(minutes[id] ?? []), countsFromZero: true)
        }
        return (first, days, nodes, recoveryMilliseconds)
    }
}
