import Engine
import Foundation
import Store

/// What a session log came to, for the page that closes it, the questions about it and its debrief.
struct SessionFacts {
    /// One exercise as it was done, for its row of the questions. `step` indexes the served spec's steps.
    struct Exercise: Identifiable {
        let step: Int
        let name: String
        /// "3 × 10 at 12.5 kg", "10, 8, 6", "20 min".
        let done: String
        let figure: String
        var id: Int { step }
    }

    let title: String
    /// From Start to the log, else the heart rate's; nil when neither is known.
    let minutes: Int?
    let plannedMinutes: Int
    let sets: Int
    /// Reps times load over every set, in kilograms.
    let kg: Double
    let early: Bool
    let everySet: Bool
    let endedAtLimit: Bool
    /// The main part's exercises the session got to.
    let exercises: [Exercise]
    /// How much of it was done, for its ring.
    let share: Double

    init(_ log: SessionLog, pounds: Bool) {
        let spec = log.served?.spec, steps = spec?.steps ?? []
        let warm = spec?.warmup.count ?? 0, main = spec?.groups.reduce(0) { $0 + $1.steps.count } ?? 0
        let byStep = Dictionary(grouping: log.results, by: \.step)
        let reached = Set(byStep.keys).union(log.timeline.filter { !$0.rest }.map(\.step))
        var exercises: [Exercise] = []
        for i in steps.indices where i >= warm && i < warm + main && (reached.isEmpty || reached.contains(i)) {
            let step = steps[i]
            let done = byStep[i].map { sets in
                SessionWords.sets(sets.compactMap { s in (s.reps.map(String.init) ?? s.seconds.map(SessionWords.length)).map { ($0, s.kg) } }, pounds: pounds)
            }
            let planned = step.seconds.map(SessionWords.length)
                ?? [step.sets.map { "\($0) ×" }, SessionWords.reps(step.reps)].compactMap(\.self).joined(separator: " ")
            exercises.append(
                Exercise(
                    step: i, name: step.name ?? menuExercise(step.variant, kit: Set(Equipment.allCases))?.name ?? "Exercise",
                    done: done ?? planned, figure: Fig.id(forMove: step.variant)))
        }
        self.exercises = Array(exercises.prefix(SessionFeedback.maxSteps))
        title = spec?.title ?? "Session"
        minutes = Self.measured(log)
        plannedMinutes = log.served?.minutes ?? 0
        sets = log.results.count
        kg = kgLifted(log.results)
        early = log.outcome == .partial
        let planned = spec?.groups.reduce(0) { n, g in
            n + g.steps.reduce(0) { $0 + ($1.seconds == nil && $1.reps != nil ? ($1.sets ?? 1) * g.rounds : 0) }
        } ?? 0
        everySet = log.outcome == .done && planned > 0 && sets >= min(planned, SetLog.maxPerLog)
        endedAtLimit = log.breaches.contains { $0.verdict == .end || $0.kind == .hrStop }
        let part = if planned > 0, sets > 0 { Double(sets) / Double(planned) } else if let m = minutes, plannedMinutes > 0 {
            Double(m) / Double(plannedMinutes)
        } else { 0.5 }
        share = early ? min(max(part, 0.08), 0.92) : 1
    }

    /// "Done. Every set.", "12 sets done.", "18 minutes done."
    var headline: String {
        if !early { return everySet ? "Done. Every set." : "Done." }
        if sets > 0 { return sets == 1 ? "One set done." : "\(sets) sets done." }
        return switch minutes {
        case nil: "Part of it done."
        case 1?: "One minute done."
        case let m?: "\(m) minutes done."
        }
    }

    static func measured(_ log: SessionLog) -> Int? {
        // The recorded length first, as `countedMinutes` has it: a session can be saved long after it ended.
        if let heart = log.heart { return heart.minutes }
        if let from = log.startedAtMs, let to = log.loggedAtMs, to > from {
            let m = Int((Double(to - from) / 60_000).rounded())
            if (1...600).contains(m) { return m }
        }
        return nil
    }
}

/// Something a session did that none before it had.
struct SessionBest: Identifiable {
    /// The exercise; nil for the session's own length.
    let variant: String?
    /// "Heaviest goblet squat".
    let title: String
    /// "15 kg, up from 12.5 kg".
    let detail: String
    var id: String { variant ?? "length" }
}

/// The bests `log` set against the logs before it: for each exercise done before, a heavier load, or at its top load more
/// reps in a set, or a longer hold; and a longer session than any. A first time is not a best.
func sessionBests(_ log: SessionLog, _ all: [SessionLog], name: (String) -> String, pounds: Bool) -> [SessionBest] {
    let at = log.loggedAtMs ?? 0
    let before = all.filter { $0.id != log.id && $0.outcome != .skipped && ($0.loggedAtMs ?? 0) < at }
    func byVariant(_ l: SessionLog) -> [(String, SetLog)] {
        let steps = l.served?.spec.steps ?? []
        return l.results.compactMap { r in steps.indices.contains(r.step) ? (steps[r.step].variant, r) : nil }
    }
    let past = Dictionary(grouping: before.flatMap(byVariant), by: \.0).mapValues { $0.map(\.1) }
    let load = { (sets: [SetLog]) in sets.filter { ($0.reps ?? 0) > 0 }.compactMap(\.kg).max() ?? 0 }
    let reps = { (sets: [SetLog], from: Double) in sets.filter { ($0.kg ?? 0) >= from }.compactMap(\.reps).max() ?? 0 }
    let hold = { (sets: [SetLog]) in sets.filter { $0.reps == nil }.compactMap(\.seconds).max() ?? 0 }
    var out: [(rank: Int, best: SessionBest)] = []
    for (variant, pairs) in Dictionary(grouping: byVariant(log), by: \.0).sorted(by: { $0.key < $1.key }) {
        guard let old = past[variant] else { continue }
        let sets = pairs.map(\.1), full = name(variant), called = full.prefix(1).lowercased() + full.dropFirst()
        let (kg, was) = (load(sets), load(old))
        if kg > was, was > 0 {
            let words = { SessionWords.load($0, pounds: pounds) }
            out.append((0, SessionBest(variant: variant, title: "Heaviest \(called)", detail: "\(words(kg)), up from \(words(was))")))
            continue
        }
        let (most, had) = (reps(sets, was), reps(old, was))
        if kg >= was, most > had, had > 0 {
            let with = was > 0 ? " at \(SessionWords.load(was, pounds: pounds))" : ""
            out.append((1, SessionBest(variant: variant, title: "Most reps, \(called)", detail: "\(most) in a set\(with), up from \(had)")))
            continue
        }
        let (held, longest) = (hold(sets), hold(old))
        if held > longest, longest > 0 {
            out.append((2, SessionBest(variant: variant, title: "Longest \(called)", detail: "\(SessionWords.length(held)), up from \(SessionWords.length(longest))")))
        }
    }
    let longest = before.compactMap(SessionFacts.measured).max() ?? 0
    if let m = SessionFacts.measured(log), longest > 0, m > longest {
        out.append((3, SessionBest(variant: nil, title: "Longest session yet", detail: "\(m) min, up from \(longest)")))
    }
    return out.sorted { $0.rank < $1.rank }.map(\.best)
}

/// The Health workout that is `log`'s session: the log was saved from 15 minutes before its start to three hours after its
/// end.
func workout(of log: SessionLog, in workouts: [HealthWorkout]) -> HealthWorkout? {
    guard let ms = log.loggedAtMs else { return nil }
    let at = Date(timeIntervalSince1970: Double(ms) / 1000)
    return workouts.filter { at >= $0.start.addingTimeInterval(-900) && at <= $0.end.addingTimeInterval(3 * 3600) }
        .min { abs($0.end.timeIntervalSince(at)) < abs($1.end.timeIntervalSince(at)) }
}

/// The medals `log`'s session earned: awarded from when it was saved to 12 hours after, before any later session was.
func medals(of log: SessionLog, in state: CoachState, logs: [SessionLog]) -> [CoachState.MedalAward] {
    guard let at = log.loggedAtMs else { return [] }
    let next = logs.filter { $0.id != log.id }.compactMap(\.loggedAtMs).filter { $0 > at }.min() ?? .max
    return state.medals.filter { $0.atMs >= at - 60_000 && $0.atMs < min(at + 12 * 3_600_000, next) }
}
