import Foundation
import Store

// Where the person is in the programme, and which session falls on which day. Port of the frozen app's
// `lib/train/plan.dart`; fixtures/known-answers/15 pins it. The week is replayed from the logs from the week the
// person chose: advance after a clean week with most sessions done, drop back a week after a bad check-in. Nothing
// advances on the calendar alone. A day inside one of the coach's authored weeks serves that week's sessions.

public enum CheckInVerdict: String, Sendable { case carryOn, dropBack }

public struct TrainState: Equatable, Sendable {
    public let week: Int
    public let lighterWeek: Bool
}

/// What one session's check-ins call for. Calling the whole session too hard in its feedback, feeling unwell or
/// wiped out straight after, or drained or worse the next morning, eases the plan back a week; ordinary tiredness
/// does not.
public func checkInVerdict(_ log: SessionLog) -> CheckInVerdict {
    log.feltAfter == .worse || log.feedback?.load == .hard || log.feltNextDay == .drained || log.feltNextDay == .worse
        ? .dropBack : .carryOn
}

/// The oldest session done (or partly done) 12 to 48 hours ago whose next-day check is unanswered. The question is
/// about the day, so one answer covers every session of it. Unanswered, it counts as fine.
public func awaitingNextDayCheck(_ logs: [SessionLog], now: Date, days: DayModel) -> SessionLog? {
    let answered = Set(logs.filter { $0.feltNextDay != nil }.map(\.plannedDay))
    var oldest: SessionLog?
    var oldestAt: Date?
    for log in logs {
        if log.outcome == .skipped || log.isSnack || answered.contains(log.plannedDay) { continue }
        let at = log.loggedAt ?? days.start(of: log.plannedDay)
        let age = now.timeIntervalSince(at)
        if age < 12 * 3600 || age > 48 * 3600 { continue }
        if oldestAt == nil || at < oldestAt! {
            oldest = log
            oldestAt = at
        }
    }
    return oldest
}

public func trainState(profile: TrainingProfile, logs: [SessionLog], now: Date, days: DayModel) -> TrainState {
    let p = position(profile, logs, now, days)
    return TrainState(week: p.week, lighterWeek: isLighterWeek(p.week))
}

/// The main sessions of the next `count` days from today, at the profile's time, leaving out any already logged.
/// Days past the current week repeat it: the next week is earned, not scheduled. `readiness` changes today's
/// sessions only. Snacks are never here. None until the person has chosen where to start.
/// A day inside one of the coach's `authored` weeks serves that week's sessions instead of the table's; while
/// `coachRuns`, readiness leaves them alone, since the coach was sent the readiness to write them.
public func upcoming(
    profile: TrainingProfile, logs: [SessionLog], readiness: Readiness = .unknown, now: Date, count: Int = 7,
    days: DayModel, authored: [CoachState.AuthoredWeek] = [], coachRuns: Bool = false
) -> [ScheduledSession] {
    guard profile.startWeek != nil else { return [] }
    let p = position(profile, logs, now, days)
    let today = days.day(containing: now)
    let week = weekSessions(p.week, equipment: Set(profile.equipment), cardio: profile.cardio)
    let daily = isDailyWeek(p.week)
    let layout = daily ? [:] : layoutWeek(week, Set(profile.weekdays.map(Int.init)))
    let logged = Set(logs.map { loggedKey($0.plannedDay, $0.sessionKey) })
    let minute = min(max(Int(profile.trainAtMinute), 0), 24 * 60 - 1)

    var out: [ScheduledSession] = []
    for i in 0..<count {
        let d = today.adding(days: i)
        // A check-in today that drops back starts tomorrow: nothing more today.
        if d < p.since { continue }
        let written = authoredWeek(for: d, in: authored)
        let plans: [(String, SessionPlan)]
        if let written {
            plans = written.sessions.filter { $0.ref.day == d.text }.map { ("\($0.ref)", planFromSnapshot($0.snapshot)) }
        } else {
            let table = daily ? [week[floorMod(p.since.days(to: d), week.count)]] : layout[days.weekday(d)] ?? []
            plans = table.enumerated().map { ("\(d.text)/\($0.offset + 1)", $0.element) }
        }
        for (ref, plan) in plans {
            if logged.contains(loggedKey(d, plan.key)) { continue }
            let shown = i == 0 && !(coachRuns && written != nil) ? applyReadiness(plan, readiness) : plan
            out.append(
                ScheduledSession(
                    plan: shown, at: days.instant(d, minute: minute), swappedFrom: shown == plan ? nil : plan,
                    ref: ref))
        }
    }
    return out
}

/// The coach's week holding `day`, if it wrote one.
public func authoredWeek(for day: DayKey, in weeks: [CoachState.AuthoredWeek]) -> CoachState.AuthoredWeek? {
    weeks.first { w in
        guard let start = DayKey(parsing: w.weekStart) else { return false }
        let offset = start.days(to: day)
        return offset >= 0 && offset < 7
    }
}

private func floorMod(_ a: Int, _ n: Int) -> Int { ((a % n) + n) % n }

// MARK: - The replay

private struct Position {
    let week: Int
    /// The day the current week began.
    let since: DayKey
}

private func position(_ profile: TrainingProfile, _ logs: [SessionLog], _ now: Date, _ days: DayModel) -> Position {
    let today = days.day(containing: now)
    let start = min(max(profile.startWeek.map(Int.init) ?? 1, 1), programmeWeeks())
    // Choosing a week starts afresh from it: logs from before are history.
    let setDay = days.day(containing: profile.weekSetAt)
    let begin = setDay > today ? today : setDay
    // Ties keep their given order, as Dart's sort does for the short lists it is handed.
    let relevant = logs.enumerated()
        .filter { !($0.element.plannedDay < begin) && !($0.element.loggedAtMs.map { $0 < profile.weekSetAtMs } ?? false) }
        .sorted { ($0.element.plannedDay, $0.offset) < ($1.element.plannedDay, $1.offset) }
        .map(\.element)

    // The logs reach back only so far, so the oldest one's key, which records the week it was served under,
    // anchors the replay.
    var week = start
    var since = begin
    for l in relevant {
        guard let keyed = sessionKeyWeek(l.sessionKey) else { continue }
        week = max(1, keyed)
        if week != start { since = l.plannedDay }
        break
    }

    var byDay: [DayKey: [SessionLog]] = [:]
    for l in relevant { byDay[l.plannedDay, default: []].append(l) }

    var lastDrop: DayKey?
    // A check-in's verdict takes effect the day after its session; today's sessions can already set tomorrow's
    // week.
    let end = today.adding(days: 1)
    var d = since.adding(days: 1)
    while !(d > end) {
        defer { d = d.adding(days: 1) }
        let v = worst(byDay[d.adding(days: -1)])
        // At most one drop a week, and never below the chosen start: bad days hold the week, they cannot wind it
        // back to the beginning.
        if v == .dropBack && (lastDrop == nil || lastDrop!.days(to: d) >= 7) {
            lastDrop = d
            let back = isLighterWeek(week) ? week : week - 1
            if back >= start && back != week {
                week = back
                since = d
            }
            continue
        }
        if d > today || since.days(to: d) < 7 { continue }
        let planned = weekSessions(week, equipment: Set(profile.equipment), cardio: profile.cardio).count
        var window: [SessionLog] = []
        for k in stride(from: 7, through: 1, by: -1) { window += byDay[d.adding(days: -k)] ?? [] }
        if !cleanWeek(window, planned) { continue }
        week += 1
        since = d
    }
    return Position(week: week, since: since)
}

private func worst(_ logs: [SessionLog]?) -> CheckInVerdict {
    (logs ?? []).contains { checkInVerdict($0) == .dropBack } ? .dropBack : .carryOn
}

/// A clean week over the last 7 days: no check-in that eases the plan back, at least 80 % of the week's sessions
/// done, and readiness downgrades on no more than 2 days. A downgraded session done counts as done; an unanswered
/// next-morning check counts as fine.
private func cleanWeek(_ window: [SessionLog], _ planned: Int) -> Bool {
    var done = Set<String>()
    var downgraded = Set<DayKey>()
    for l in window {
        if checkInVerdict(l) != .carryOn { return false }
        if l.sessionKey.contains(readinessKeyMark) { downgraded.insert(l.plannedDay) }
        if l.outcome == .done && sessionKeyWeek(l.sessionKey) != nil {
            done.insert(loggedKey(l.plannedDay, l.sessionKey))
        }
    }
    return planned > 0 && done.count * 5 >= planned * 4 && downgraded.count <= 2
}

private func loggedKey(_ day: DayKey, _ key: String) -> String {
    let base = key.range(of: readinessKeyMark).map { String(key[..<$0.lowerBound]) } ?? key
    return "\(day.text) \(base)"
}

// MARK: - Placing a week's sessions on weekdays

private func isHard(_ p: SessionPlan) -> Bool { p.kind == .intervals || p.kind == .strength }
private func isIntervals(_ p: SessionPlan) -> Bool { p.kind == .intervals }
private func isLegHeavy(_ p: SessionPlan) -> Bool {
    p.kind == .strength && (p.key.hasSuffix("str-a") || p.key.hasSuffix("str-c"))
}

/// Sessions on the chosen weekdays, at most two a day (lifting first). A week with more than two a day's worth
/// borrows the free days furthest from the chosen ones. Hard sessions (intervals, strength) are placed by trying
/// every arrangement: never two interval days in a row, no intervals the day after leg-heavy strength (A or C),
/// strength and intervals on different days where possible (§4.1), and as few hard days back to back as the days
/// allow, counting Sunday to Monday. Easy sessions fill the emptiest days.
private func layoutWeek(_ sessions: [SessionPlan], _ chosen: Set<Int>) -> [Int: [SessionPlan]] {
    var days = chosen.filter { (1...7).contains($0) }.sorted()
    if days.isEmpty { days = [1, 3, 5] }
    let needed = min(7, (sessions.count + 1) / 2)
    while days.count < needed {
        days.append(farthestFreeDay(days))
        days.sort()
    }
    let n = days.count
    let hard = sessions.filter(isHard)
    let easy = sessions.filter { !isHard($0) }

    var best = [Int](repeating: 0, count: hard.count)
    var bestCost = 1 << 30
    var pick = [Int](repeating: 0, count: hard.count)
    var combos = 1
    for _ in hard { combos *= n }
    for c in 0..<combos {
        var x = c
        // The last session varies fastest, so among equal costs the first found keeps the sessions in their order
        // through the week.
        for i in stride(from: hard.count - 1, through: 0, by: -1) {
            pick[i] = x % n
            x /= n
        }
        let cost = placementCost(pick, hard, days)
        if cost < bestCost {
            bestCost = cost
            best = pick
        }
    }

    var byDay: [Int: [SessionPlan]] = [:]
    for d in days { byDay[d] = [] }
    for i in hard.indices { byDay[days[best[i]]]!.append(hard[i]) }
    // Easy sessions go to the emptiest day, then away from their own kind: not two of a kind on one day, nor on
    // neighbouring days.
    let cap = sessions.count <= 2 * n ? 2 : 3
    for p in easy {
        let fam = family(p)
        func same(_ day: Int) -> Bool { byDay[day]!.contains { family($0) == fam } }
        var target: Int?
        var targetScore: [Int]?
        for d in days {
            let l = byDay[d]!
            if l.count >= cap { continue }
            let score = [
                l.count, same(d) ? 1 : 0, days.contains { cyclicGap($0, d) == 1 && same($0) } ? 1 : 0,
            ]
            if targetScore == nil || less(score, targetScore!) {
                target = d
                targetScore = score
            }
        }
        byDay[target ?? days[0]]!.append(p)
    }
    return byDay.mapValues { l in l.filter { $0.kind == .strength } + l.filter { $0.kind != .strength } }
}

private func placementCost(_ pick: [Int], _ hard: [SessionPlan], _ days: [Int]) -> Int {
    let n = days.count
    var per = [[SessionPlan]](repeating: [], count: n)
    for i in hard.indices { per[pick[i]].append(hard[i]) }
    var cost = 0
    for l in per {
        let intervals = l.filter(isIntervals).count
        let strength = l.count - intervals
        if l.count > 2 || intervals > 1 || strength > 1 { cost += 1000 }
        if l.count == 2 { cost += 30 }
        if intervals > 0 && strength > 0 { cost += 20 }
    }
    for a in 0..<n {
        for b in 0..<n {
            if a == b || per[a].isEmpty || per[b].isEmpty { continue }
            if floorMod(days[b] - days[a], 7) != 1 { continue }
            cost += 10
            let aInt = per[a].contains(where: isIntervals)
            let bInt = per[b].contains(where: isIntervals)
            if !aInt && !bInt { cost += 5 }
            if aInt && bInt { cost += 100 }
            if per[a].contains(where: isLegHeavy) && bInt { cost += 40 }
        }
    }
    return cost
}

/// A session's template within its week: its key without the count suffix.
private func family(_ p: SessionPlan) -> String {
    guard let r = p.key.range(of: "-[0-9]+$", options: .regularExpression) else { return p.key }
    return String(p.key[..<r.lowerBound])
}

private func cyclicGap(_ a: Int, _ b: Int) -> Int {
    let diff = abs(a - b)
    return min(diff, 7 - diff)
}

private func less(_ a: [Int], _ b: [Int]) -> Bool {
    for i in a.indices where a[i] != b[i] { return a[i] < b[i] }
    return false
}

/// The free day furthest from the chosen ones, then with the fewest chosen neighbours, then the earliest.
private func farthestFreeDay(_ days: [Int]) -> Int {
    var best = 0
    var bestScore: [Int]?
    for c in 1...7 where !days.contains(c) {
        var gap = 7
        for d in days { gap = min(gap, cyclicGap(c, d)) }
        let neighbours = days.filter { cyclicGap(c, $0) == 1 }.count
        let score = [-gap, neighbours]
        if bestScore == nil || less(score, bestScore!) {
            best = c
            bestScore = score
        }
    }
    return best
}
