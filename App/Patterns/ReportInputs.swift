import Engine
import Foundation
import Store

/// What the insights engine reads beyond entries, sessions and the calendar, each built from what the journal holds. A day nothing was recorded on is left out, never filled with 0.
enum ReportInputs {
    /// Mood logs with the words picked. "Can't say", a locked log and an unanswered prompt give none. A log about today
    /// counts on the day it names.
    @MainActor static func moods(_ records: [SealedRecord], days: DayModel) -> [MoodMoment] {
        let vocabulary = MoodVocabulary.shared
        return records.compactMap { record -> MoodMoment? in
            guard let mood = record.mood, case .log(let log)? = mood.content, !log.cantSay else { return nil }
            let words = log.feelings.compactMap { f in
                vocabulary.family(f.family).map { (f.word.flatMap { vocabulary.word($0)?.label } ?? $0.label).lowercased() }
            }
            guard !words.isEmpty else { return nil }
            var at = mood.createdAt.date
            if log.span == .today, let day = log.day.flatMap(DayKey.init(parsing:)), days.day(containing: at) != day {
                at = days.start(of: day).addingTimeInterval(12 * 3600)
            }
            // Only a feeling picked by its word has a place on the wheel both ways, and only an answer about a moment the
            // app drew says how the person usually is.
            let place = log.feelings.first.flatMap { f in f.word.flatMap { MoodValence.words[$0] } }
            let drawn = log.promptKind == .checkIn && log.span == .now ? log.promptedAtMs : nil
            return MoodMoment(
                at: at, words: words, pleasantness: place?.valence, energy: place?.arousal,
                drawnAt: drawn.map { Date(timeIntervalSince1970: Double($0) / 1000) })
        }
    }

    /// One moment per item, so an item already logged as a habit's entry is counted there and not again. A meal is placed by its day and time; without a time, by when it was
    /// logged if that was the same day, else midday.
    static func meals(_ meals: [Meal], days: DayModel) -> [MealMoment] {
        meals.flatMap { meal -> [MealMoment] in
            guard let day = DayKey(parsing: meal.day) else { return [] }
            let start = days.start(of: day)
            var at = start.addingTimeInterval(12 * 3600)
            if let time = meal.time, let h = Int(time.prefix(2)), let m = Int(time.suffix(2)) {
                at = start.addingTimeInterval(Double(h * 3600 + m * 60))
            } else {
                let logged = Date(timeIntervalSince1970: Double(meal.atMs) / 1000)
                if days.day(containing: logged) == day { at = logged }
            }
            guard !meal.items.isEmpty else { return [MealMoment(at: at)] }
            return meal.items.map { item in
                let n = item.nutrients.values
                return MealMoment(
                    at: at, countsAs: item.counts?.first?.habit, kinds: item.saved ? [item.name] : [], kcal: n[.kcal],
                    caffeineMg: n[.caffeineMg], alcoholG: n[.alcoholG])
            }
        }
    }

    static func checkIns(_ records: [SealedRecord]) -> [UrgeCheckIn] {
        records.compactMap { r in
            guard let c = r.checkIn, let strength = c.strength else { return nil }
            return UrgeCheckIn(
                at: r.createdAt.date, drawnAt: c.promptedAtMs.map { Date(timeIntervalSince1970: Double($0) / 1000) },
                strength: Int(strength))
        }
    }

    /// Nil until Apple Health has given a day.
    static func health(_ daily: HealthDaily?) -> [HealthDay]? {
        guard let daily, !daily.days.isEmpty else { return nil }
        return daily.days.compactMap { key, day in
            DayKey(parsing: key).map {
                HealthDay(
                    day: $0, sleepMinutes: day["sleepAsleep"], hrv: day["heartRateVariabilitySDNN"], restingRate: day["restingHeartRate"],
                    steps: day["stepCount"])
            }
        }.sorted { $0.day < $1.day }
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
}
