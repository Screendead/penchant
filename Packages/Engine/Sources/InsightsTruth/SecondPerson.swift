import Engine
import Foundation
import Store

// The second generator: stage 2's made-up person (ported from the Dart test/insights/links/synthetic_person.dart),
// a journal and every stream with the structure real ones share and no link between a habit and a stream. Wine is
// heavier on Fridays and Saturdays and comes in runs; every stream has the same week in it; mood, weight and urge
// carry over; mood and the urge drift through the day; a prompt left unanswered is sometimes answered at the
// evening's first glass; one dinner in five is logged with a glass that is also a Wine entry. No Health.

public let secondStart = DayKey(year: 2026, month: 3, day: 2)!

public func secondPerson(seed: UInt64, days: Int = 180, checkInsPerDay: Int = 3, answered: Double = 0.6) -> TruthPerson {
    var r = TruthRandom(seed: seed, salt: 0x5EC0)
    var uses: [HabitUse] = []
    var moods: [MoodMoment] = []
    var meals: [MealMoment] = []
    var sessions: [SessionMoment] = []
    var weights: [WeightMoment] = []
    var urges: [UrgeMoment] = []
    var checkIns: [UrgeCheckIn] = []
    var moodSlow = 0.0, energySlow = 0.0, urgeSlow = 0.0, kg = 78.0
    var wineBefore = false
    for k in 0..<days {
        let day = secondStart.adding(days: k)
        func at(_ minutes: Int) -> Date { truthTime(day, minutes) }
        let weekend = day.weekdayIndex == 4 || day.weekdayIndex == 5
        moodSlow = 0.6 * moodSlow + 0.2 * r.normal()
        energySlow = 0.6 * energySlow + 0.2 * r.normal()
        urgeSlow = 0.6 * urgeSlow + 0.5 * r.normal()

        func feeling(_ minutes: Int) -> (valence: Double, energy: Double) {
            let valence = clampUnit(0.1 + (weekend ? 0.2 : 0) + moodSlow + 0.25 * r.normal())
            let energy = clampUnit(0.3 - 0.5 * Double(minutes - 540) / 720 + energySlow + 0.25 * r.normal())
            return (valence, energy)
        }

        let wine = r.nextDouble() < (weekend ? 0.8 : (wineBefore ? 0.5 : 0.3))
        let glasses = wine ? 1 + r.poisson(weekend ? 2 : 0.8) : 0
        let counted = wine && r.nextDouble() < 0.2
        for g in 0..<glasses {
            let minutes = 18 * 60 + 30 + 45 * g + r.nextInt(30)
            uses.append(HabitUse(habitID: "wine", at: at(minutes), measure: 1))
            if r.nextInt(3) == 0 {
                let f = feeling(minutes)
                moods.append(MoodMoment(at: at(minutes), words: [], pleasantness: f.valence, energy: f.energy))
            }
        }
        wineBefore = wine
        let cups = 1 + r.poisson(1.2)
        for c in 0..<cups { uses.append(HabitUse(habitID: "coffee", at: at(7 * 60 + 30 + 150 * c + r.nextInt(60)), measure: 1)) }
        if r.nextBool() { uses.append(HabitUse(habitID: "snack", at: at(15 * 60 + r.nextInt(120)), measure: 1)) }

        let part = 720 / checkInsPerDay
        for c in 0..<checkInsPerDay {
            let prompted = 540 + part * c + r.nextInt(part)
            let late = r.nextDouble() >= answered
            // Left alone, then answered with the phone in hand for the first glass.
            if late, !(wine && prompted < 18 * 60 && r.nextDouble() < 0.3) { continue }
            let minutes = late ? 18 * 60 + 32 : prompted + r.nextInt(10)
            let urge = 0.8 + (weekend ? 0.5 : 0) + 1.5 * Double(minutes - 540) / 720 + urgeSlow
            checkIns.append(UrgeCheckIn(at: at(minutes), drawnAt: at(prompted), strength: min(5, max(0, Int(urge.rounded())))))
            let f = feeling(minutes)
            moods.append(MoodMoment(at: at(minutes), words: [], pleasantness: f.valence, energy: f.energy, drawnAt: at(prompted)))
        }
        if r.nextDouble() < 0.15 {
            let minutes = 600 + r.nextInt(600)
            let f = feeling(minutes)
            moods.append(MoodMoment(at: at(minutes), words: [], pleasantness: clampUnit(f.valence - 0.4), energy: f.energy))
        }

        if r.nextDouble() < 0.85 {
            func meal(_ minutes: Int, _ kcal: Double, caffeineMg: Double? = nil, alcoholG: Double? = nil, countsAs: String? = nil) {
                meals.append(MealMoment(at: at(minutes), countsAs: countsAs, kcal: kcal, caffeineMg: caffeineMg, alcoholG: alcoholG))
            }
            meal(8 * 60 + r.nextInt(60), 400 + 120 * r.normal(), caffeineMg: r.nextBool() ? 80 : nil)
            if r.nextDouble() < 0.8 { meal(13 * 60 + r.nextInt(60), 650 + 180 * r.normal()) }
            let dinner = 19 * 60 + r.nextInt(120)
            meal(dinner, 800 + 220 * r.normal(), alcoholG: r.nextDouble() < (weekend ? 0.5 : 0.15) ? 16 : nil)
            if counted { meal(dinner, 120, alcoholG: 14, countsAs: "wine") }
        }

        if [0, 2, 4].contains(day.weekdayIndex) {
            let did = r.nextDouble()
            sessions.append(SessionMoment(
                day: day, state: did < 0.75 ? .done : did < 0.9 ? .partial : .skipped, at: did < 0.9 ? at(17 * 60 + r.nextInt(60)) : nil,
                effort: did < 0.9 ? 11 + r.nextInt(6) : nil))
        }

        kg += 0.05 * r.normal()
        if r.nextDouble() < 0.7 { weights.append(WeightMoment(at: at(7 * 60 + r.nextInt(30)), kg: kg + 0.4 * r.normal())) }

        let noted = r.poisson(weekend ? 0.5 : 0.25)
        for _ in 0..<noted {
            let minutes = 16 * 60 + r.nextInt(300)
            let had = wine && r.nextDouble() < 0.2
            let strength = min(5, max(1, Int((2.5 + urgeSlow + r.normal()).rounded())))
            urges.append(UrgeMoment(habitID: "wine", at: at(minutes), strength: strength, outcome: had ? .hadOne : r.nextBool() ? .passed : .unknown))
        }
    }
    let created = truthTime(secondStart, 0)
    let journal = JournalDays(
        dayModel: truthZone, habits: ["wine", "coffee", "snack"].map { HabitInfo(id: $0, createdAt: created, archived: false) },
        uses: uses)
    return TruthPerson(
        input: InsightsInput(
            today: secondStart.adding(days: days - 1), journal: journal, moods: moods, meals: meals, sessions: sessions,
            weights: weights, habitNames: ["wine": "Wine", "coffee": "Coffee", "snack": "Snack"], urges: urges, checkIns: checkIns,
            alcoholHabits: ["wine"], caffeineHabits: ["coffee"]),
        planted: [], drivenPairs: [], days: days)
}
