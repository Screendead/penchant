import CoachPhone
import Engine
import Foundation
import Store

/// What the older app told its coach on every message besides the journal itself (`lib/train/coach/turn.dart` on `master`):
/// who they are, how their weeks stand, and, under each one's own tick, Health, the calendar and mood. Figures the phone
/// worked out: the coach quotes them and adds none up.
@MainActor enum KnownParts {
    static let seriesDays = 14, weightWeeks = 12, busyDays = 14, maxBusy = 150, moodDayWords = 3

    // MARK: Who they are

    static func person(_ journal: JournalModel) -> AttachedPart? {
        guard let p = journal.trainingProfile else { return nil }
        let year = Int(journal.today.text.prefix(4)) ?? 0
        var o: [String: WireValue] = [
            "age": .number(Double(min(max(year - Int(p.birthYear), 10), 110))), "cardio": .string(p.cardio.rawValue),
        ]
        if let hr = p.restingHr, (20...150).contains(hr) { o["restingHr"] = .number(Double(hr)) }
        // Weighed, it is Health's to share and stands in `body`; this is the one typed in the profile.
        if let kg = p.bodyKg, (20...400).contains(kg) { o["bodyKg"] = FoodParts.number(kg) }
        return AttachedPart(.training, .object(o), count: "your age, build and cardio")
    }

    // MARK: How the weeks stand

    /// The streak, this week against last, the share done in four weeks and the nearest medals (`coachStats`).
    static func standing(_ journal: JournalModel) -> AttachedPart? {
        guard journal.trainingProfile != nil else { return nil }
        let state = journal.coachState, today = journal.today, monday = today.monday
        let facts =
            journal.sessionLogs.filter { !$0.isSnack }.map { logFact($0, days: journal.days, today: today) }
            + creditFacts(state, days: journal.days)
        let report = journal.record(journal.sessionLogs)
        func week(_ start: DayKey) -> (sessions: Int, minutes: Int) {
            let mine = facts.filter { $0.outcome != .skipped && $0.day >= start && $0.day < start.adding(days: 7) }
            return (mine.count, mine.reduce(0) { $0 + $1.minutes })
        }
        let now = week(monday), last = week(monday.adding(days: -7))
        var o: [String: WireValue] = [
            "streakWeeks": .number(Double(report.streak)), "longestStreakWeeks": .number(Double(report.longestStreak)),
            "sessionsThisWeek": .number(Double(now.sessions)), "sessionsLastWeek": .number(Double(last.sessions)),
            "minutesThisWeek": .number(Double(now.minutes)), "minutesLastWeek": .number(Double(last.minutes)),
            "owed": .number(Double(report.owed.count)),
        ]
        let from = today.adding(days: -27).text
        let counted = report.statuses.filter { $0.entry.ref.day >= from && $0.status != .excused }
        if !counted.isEmpty {
            let kept = counted.filter { [.kept, .partial, .madeUp].contains($0.status) }.count
            o["doneShare4Weeks"] = .number((Double(kept) / Double(counted.count) * 100).rounded() / 100)
        }
        let held = Set(state.medals.map(\.id))
        let ladders: [(prefix: String, steps: [Int], have: Double, unit: String)] = [
            ("sessions-", [10, 50, 100], Double(report.doneSessions), "sessions"), ("hours-", [10, 25, 50, 100], report.hours, "hours"),
            ("streak-", [4, 12, 26, 52], Double(report.streak), "weeks"),
        ]
        let next = ladders.compactMap { l -> (Double, WireValue)? in
            guard let need = l.steps.first(where: { !held.contains("\(l.prefix)\($0)") }), let rule = medalRule("\(l.prefix)\(need)") else { return nil }
            let had = (l.have * 10).rounded() / 10
            return (l.have / Double(need), .object(["title": .string(rule.title), "progress": .string("\(journal.number(had)) of \(need) \(l.unit)")]))
        }.sorted { $0.0 > $1.0 }.prefix(2)
        if !next.isEmpty { o["nextMedals"] = .array(next.map(\.1)) }
        let lately = Int64(journal.days.start(of: today.adding(days: -13)).timeIntervalSince1970 * 1000)
        let won = state.medals.filter { $0.atMs >= lately }.compactMap { medalRule($0.id)?.title }
        if !won.isEmpty { o["medalsIn14Days"] = .array(won.map(WireValue.string)) }
        return AttachedPart(.training, .object(o), count: "your streak and weeks")
    }

    // MARK: Food

    /// The guide as the Food pages show it, each item with its reasons (`GuideItem.toJson`).
    static func mealGuide(_ journal: JournalModel) -> AttachedPart? {
        let rows = journal.mealGuide.items.prefix(10).map { i -> WireValue in
            var o: [String: WireValue] = ["text": .string(String(i.what.prefix(300)))]
            for (key, words) in [("why", i.why), ("does", i.does), ("wont", i.wont), ("evidence", i.evidence)] {
                if let words { o[key] = .string(String(words.prefix(300))) }
            }
            return .object(o)
        }
        return rows.isEmpty ? nil : AttachedPart(.food, .array(Array(rows)), count: "your meal guide")
    }

    // MARK: Health

    /// This week against last as means, fitness as four-week medians, two weeks of steps and workout minutes, twelve weekly
    /// mean weights: never a single reading (`CoachHealthShare.toJson`).
    static func health(_ journal: JournalModel) -> AttachedPart? {
        guard let daily = journal.derived.health.value else { return nil }
        return health(daily, today: journal.today).map { AttachedPart(.health, $0, count: "your sleep, heart and steps") }
    }

    static func health(_ daily: HealthDaily, today: DayKey) -> WireValue? {
        func span(_ metric: String, _ from: Int, _ to: Int) -> [Double] {
            (to...from).compactMap { daily.days[today.adding(days: -$0).text]?[metric] }.filter { $0.isFinite && $0 >= 0 }
        }
        func mean(_ v: [Double]) -> Double? { v.isEmpty ? nil : v.reduce(0, +) / Double(v.count) }
        func median(_ v: [Double]) -> Double? {
            guard !v.isEmpty else { return nil }
            let s = v.sorted(), mid = s.count / 2
            return s.count.isMultiple(of: 2) ? (s[mid - 1] + s[mid]) / 2 : s[mid]
        }
        func rounded(_ v: Double, _ places: Double = 1) -> WireValue { .number((v * places).rounded() / places) }
        var o: [String: WireValue] = [:]
        func pair(_ name: String, _ now: (String, Double?), _ was: (String, Double?), places: Double = 1) {
            var p: [String: WireValue] = [:]
            for (key, v) in [now, was] { if let v { p[key] = rounded(v, places) } }
            if !p.isEmpty { o[name] = .object(p) }
        }
        for (name, metric, per, places) in [
            ("hrvMs", "heartRateVariabilitySDNN", 1.0, 1.0), ("restingHr", "restingHeartRate", 1, 1), ("sleepHours", "sleepAsleep", 60, 10),
        ] {
            pair(name, ("thisWeek", mean(span(metric, 6, 0)).map { $0 / per }), ("lastWeek", mean(span(metric, 13, 7)).map { $0 / per }), places: places)
        }
        pair("vo2Max", ("last4Weeks", median(span("vo2Max", 27, 0))), ("previous4Weeks", median(span("vo2Max", 55, 28))), places: 10)
        for (name, metric) in [("steps", "stepCount"), ("workoutMinutes", "workoutMinutes")] {
            var days: [String: WireValue] = [:]
            for back in 0..<seriesDays {
                let day = today.adding(days: -back).text
                if let v = daily.days[day]?[metric] { days[day] = rounded(v) }
            }
            if !days.isEmpty { o[name] = .object(days) }
        }
        var weeks: [String: WireValue] = [:]
        for back in 0..<weightWeeks {
            let monday = today.monday.adding(days: -7 * back)
            let kg = (0..<7).compactMap { daily.days[monday.adding(days: $0).text]?["bodyMass"] }.filter { (20...400).contains($0) }
            if let kg = mean(kg) { weeks[monday.text] = rounded(kg, 10) }
        }
        if !weeks.isEmpty { o["weeklyMeanKg"] = .object(weeks) }
        return o.isEmpty ? nil : .object(o)
    }

    /// Each session's heart rate, by the id `logs` gives it.
    static func sessionHearts(_ journal: JournalModel) -> AttachedPart? {
        let from = journal.today.adding(days: -TrainingParts.logDays).text
        var rows: [String: WireValue] = [:]
        for l in journal.sessionLogs where l.plannedFor >= from && !l.isSnack {
            guard let h = l.heart else { continue }
            var figures = [("avgBpm", h.avgBpm), ("maxBpm", h.maxBpm), ("minutes", h.minutes)]
            if h.targeted > 0 { figures += [("belowMin", h.below), ("inMin", h.within), ("aboveMin", h.above)] }
            rows[l.id] = .object(Dictionary(uniqueKeysWithValues: figures.map { ($0.0, .number(Double($0.1))) }))
        }
        guard !rows.isEmpty else { return nil }
        return AttachedPart(.health, .object(rows), count: TalkParts.counted(rows.count, "session's heart rate", "sessions' heart rates"))
    }

    // MARK: Mood

    /// Each of the last fourteen days with a mood logged: means and the words picked most, never a time or what it was about
    /// (`coachMoodDays`).
    static func moodDays(_ journal: JournalModel) -> AttachedPart? {
        let first = journal.today.adding(days: -(seriesDays - 1))
        let points = journal.moodPoints(journal.records[.moods] ?? []).filter { $0.day >= first && $0.day <= journal.today }
        guard !points.isEmpty else { return nil }
        let asked = Set(journal.moods.filter { if case .log(let log)? = $0.content { log.prompted } else { false } }.map(\.id))
        func share(_ v: Double, of n: Int) -> WireValue { .number((v / Double(n) * 100).rounded() / 100) }
        let rows = Dictionary(grouping: points, by: \.day).sorted { $0.key < $1.key }.map { day, logs -> WireValue in
            var named: [String: Int] = [:]
            for p in logs { named[p.name, default: 0] += 1 }
            let words = named.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }.prefix(moodDayWords)
            return .object([
                "date": .string(day.text), "logs": .number(Double(logs.count)),
                "pleasantness": share(logs.reduce(0) { $0 + $1.pleasantness }, of: logs.count),
                "energy": share(logs.reduce(0) { $0 + $1.energy }, of: logs.count),
                "words": .array(words.map { .string($0.key) }),
                "askedByTheApp": share(Double(logs.filter { asked.contains($0.id) }.count), of: logs.count),
            ])
        }
        return AttachedPart(.mood, .array(rows), count: TalkParts.counted(rows.count, "day of mood", "days of mood"))
    }

    // MARK: Calendar

    /// When they are busy in the next two weeks, and nothing else of any event.
    static func calendar(_ journal: JournalModel) async -> AttachedPart? {
        guard let source = journal.patterns?.calendar, source.access() == .allowed else { return nil }
        let now = journal.clock(), end = journal.days.start(of: journal.today.adding(days: busyDays + 1))
        let rows = busy(await source.busy(from: now, to: end), from: now, to: end).map {
            WireValue.object(["start": TalkParts.local($0.start, journal), "end": TalkParts.local($0.end, journal)])
        }
        return AttachedPart(.calendar, .object(["busy": .array(rows)]), count: "your busy times")
    }

    /// Clipped to the span, overlapping or touching ones joined (`busySpans`).
    static func busy(_ events: [DateInterval], from: Date, to: Date) -> [DateInterval] {
        var out: [DateInterval] = []
        for e in events.filter({ $0.end > from && $0.start < to && $0.duration > 0 }).sorted(by: { $0.start < $1.start }) {
            let start = max(e.start, from), end = min(e.end, to)
            if let last = out.last, start <= last.end {
                out[out.count - 1] = DateInterval(start: last.start, end: max(last.end, end))
            } else {
                out.append(DateInterval(start: start, end: end))
            }
        }
        return Array(out.prefix(maxBusy))
    }
}
