import Engine
import Foundation
import Store

/// What the insights engine reads beyond entries, urges, sessions and the calendar, each built from what the journal
/// or this phone already holds. A day nothing was recorded on is left out, never filled with 0.
enum ReportInputs {
    /// `health-daily`'s metric ids for the measures the engine reads.
    static let healthIDs: [String: HealthMeasure] = [
        "sleepAsleep": .sleepAsleep, "sleepOnset": .sleepOnset, "sleepEnd": .sleepEnd, "sleepCore": .sleepCore,
        "sleepDeep": .sleepDeep, "sleepREM": .sleepREM, "heartRateVariabilitySDNN": .hrv,
        "restingHeartRate": .restingHeartRate, "respiratoryRate": .respiratoryRate, "stepCount": .stepCount,
        "activeEnergyBurned": .activeEnergy, "moodValence": .stateOfMind,
    ]

    /// A check-in mood answered this long after its prompt counts as drawn.
    static let drawnWithin: TimeInterval = 60 * 60

    /// Each day Health gave a measure the engine reads; nil when it gave none (not connected).
    static func health(_ daily: HealthDaily?) -> [HealthDay]? {
        guard let daily else { return nil }
        var out: [HealthDay] = []
        for (text, row) in daily.days {
            guard let day = DayKey(parsing: text) else { continue }
            var values: [HealthMeasure: Double] = [:]
            for (id, value) in row where value.isFinite {
                if let measure = healthIDs[id] { values[measure] = value }
            }
            if !values.isEmpty { out.append(HealthDay(day: day, values: values)) }
        }
        guard !out.isEmpty else { return nil }
        return out.sorted { $0.day < $1.day }
    }

    /// Mood logs with what they felt like and the words picked. "Can't say", a locked log and an unanswered prompt
    /// give none. A log about today counts on the day it names.
    @MainActor static func moods(_ records: [SealedRecord], days: DayModel) -> [MoodMoment] {
        let vocabulary = MoodVocabulary.shared
        return records.compactMap { record -> MoodMoment? in
            guard let mood = record.mood, case .log(let log)? = mood.content, !log.cantSay else { return nil }
            var pleasant: [Double] = []
            var energy: [Double] = []
            var words: [String] = []
            for f in log.feelings {
                guard let family = vocabulary.family(f.family) else { continue }
                let word = f.word.flatMap { MoodValence.words[$0] }.flatMap { $0.family == f.family ? $0 : nil }
                pleasant.append(word?.valence ?? family.valence)
                energy.append(word?.arousal ?? 0)
                words.append((f.word.flatMap { vocabulary.word($0)?.label } ?? family.label).lowercased())
            }
            guard !pleasant.isEmpty else { return nil }
            var at = mood.createdAt.date
            if log.span == .today, let day = log.day.flatMap(DayKey.init(parsing:)), days.day(containing: at) != day {
                at = days.start(of: day).addingTimeInterval(12 * 3600)
            }
            let p = pleasant.reduce(0, +) / Double(pleasant.count)
            let e = energy.reduce(0, +) / Double(energy.count)
            if let prompted = drawn(log, answeredAt: mood.createdAt.date) {
                return MoodMoment(at: at, pleasantness: p, energy: e, source: .drawn, drawnAt: prompted.at, odds: prompted.odds, words: words)
            }
            return MoodMoment(at: at, pleasantness: p, energy: e, source: .selfLogged, words: words)
        }
    }

    /// The check-in prompt a log answered, when it was drawn at random and answered within the hour.
    static func drawn(_ log: MoodLog, answeredAt: Date) -> (at: Date, odds: Double)? {
        guard log.prompted, log.promptKind == .checkIn, let ms = log.promptedAtMs, let odds = log.odds else { return nil }
        let at = Date(timeIntervalSince1970: Double(ms) / 1000)
        let after = answeredAt.timeIntervalSince(at)
        return after >= 0 && after <= drawnWithin ? (at, odds) : nil
    }

    /// Every check-in prompt shown, from the mood records that answered or missed it, with the urge a check-in at
    /// the same prompt gave.
    static func prompts(moods: [SealedRecord], checkIns: [SealedRecord]) -> [PromptMoment] {
        var urges: [Int64: Int] = [:]
        for record in checkIns {
            guard let c = record.checkIn, let ms = c.promptedAtMs, let s = c.strength else { continue }
            urges[ms] = Int(s)
        }
        return moods.compactMap { record -> PromptMoment? in
            guard let content = record.mood?.content else { return nil }
            var kind: MoodPromptKind?
            var ms: Int64?
            var odds: Double?
            var answered = false
            switch content {
            case .log(let l):
                if l.prompted { kind = l.promptKind }
                ms = l.promptedAtMs
                odds = l.odds
                answered = true
            case .miss(let m):
                kind = m.promptKind
                ms = m.promptedAtMs
                odds = m.odds
            }
            guard kind == .checkIn, let ms, let odds else { return nil }
            let at = Date(timeIntervalSince1970: Double(ms) / 1000)
            return PromptMoment(at: at, odds: odds, answered: answered, urge: answered ? urges[ms] : nil)
        }
    }

    /// One moment per item, so an item already logged as a habit's entry is counted there and not again. A figure
    /// an item does not give stays unknown. A meal is placed by its day and time; without a time, by when it was
    /// logged if that was the same day, else midday.
    static func meals(_ meals: [Meal], days: DayModel) -> [MealMoment] {
        meals.flatMap { meal -> [MealMoment] in
            guard let day = DayKey(parsing: meal.day) else { return [] }
            let start = days.start(of: day)
            var at = start.addingTimeInterval(12 * 3600)
            let timed = meal.time != nil
            if let time = meal.time, let h = Int(time.prefix(2)), let m = Int(time.suffix(2)) {
                at = start.addingTimeInterval(Double(h * 3600 + m * 60))
            } else {
                let logged = Date(timeIntervalSince1970: Double(meal.atMs) / 1000)
                if days.day(containing: logged) == day { at = logged }
            }
            guard !meal.items.isEmpty else { return [MealMoment(at: at, timed: timed)] }
            return meal.items.map { item in
                let n = item.nutrients.values
                return MealMoment(
                    at: at, kcal: n[.kcal], caffeineMg: n[.caffeineMg], alcoholG: n[.alcoholG],
                    countsAs: item.counts?.first?.habit, kinds: item.saved ? [item.name] : [], timed: timed)
            }
        }
    }

    static func weights(_ records: [SealedRecord]) -> [WeightMoment] {
        records.compactMap { r in
            r.weighIn.map { WeightMoment(at: Date(timeIntervalSince1970: Double($0.atMs) / 1000), kg: $0.kg) }
        }
    }

    /// Per saved day, the habits marked clean; nil for every habit.
    static func cleanDays(_ records: [SealedRecord]) -> [DayKey: Set<String>?] {
        var out: [DayKey: Set<String>?] = [:]
        for record in records {
            guard let state = record.dayState, let day = DayKey(parsing: state.day) else { continue }
            out[day] = state.clean.map(Set.init)
        }
        return out
    }

    /// The top step passed on each saved day, 0 for a saved day with none; nil with no day saved. A day with no
    /// record is not known.
    static func screen(_ records: [SealedRecord]) -> [ScreenLadderDay]? {
        let days = records.compactMap { record -> ScreenLadderDay? in
            guard let o = record.opened, let text = o["day"]?.string, let day = DayKey(parsing: text) else { return nil }
            let steps = (o["steps"]?.array ?? []).compactMap { $0.object?["step"]?.int }
            return ScreenLadderDay(day: day, minutes: Int(steps.max() ?? 0))
        }
        return days.isEmpty ? nil : days.sorted { $0.day < $1.day }
    }

    /// The days the coach set a week or a block of the plan. The coach state keeps only its latest weeks, so older
    /// changes are not known.
    static func planChanges(_ state: CoachState, days: DayModel) -> [DayKey] {
        let stamps = state.weeks.map(\.setAtMs) + (state.block.map { [$0.setAtMs] } ?? [])
        let changed = Set(stamps.map { days.day(containing: Date(timeIntervalSince1970: Double($0) / 1000)) })
        return changed.sorted()
    }
}
