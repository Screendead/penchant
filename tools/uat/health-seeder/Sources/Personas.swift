import Foundation

enum WorkoutKind: String { case walk, run, strength, cycle, yoga }

struct WorkoutSpec {
  let kind: WorkoutKind
  let startHour: Double
  let minutes: Double
  let km: Double  // 0 for strength
}

enum CalendarFlavour {
  case none, sparse, light, moderate, meetingHeavy, designer, retiree, family, gym, travel, therapy, shift, gig, student
}

struct Persona {
  let id: String
  var days: Int
  let steps: Double
  let stepsSD: Double
  let sleepHours: Double
  let sleepSD: Double
  let bedtime: Double  // hour of day, may pass 24
  let bedtimeSD: Double
  let restingHR: Double
  let hrv: Double
  // The chance a given day is a bad one: a broken night with low HRV (sam), or
  // a worse resting heart rate and HRV (marcus).
  var badDayRate = 0.0
  // Whether a bad day also breaks the night that follows (sam), or only shows
  // in resting heart rate and HRV (marcus).
  var badNights = true
  // Days ago, inclusive, with no Health data at all (a Watch left in a drawer).
  var gap: ClosedRange<Int>? = nil
  var bodyMass: (start: Double, perDay: Double, everyDays: Int)? = nil
  var mindfulRate = 0.0
  var calendar: CalendarFlavour = .moderate
  var workouts: (_ weekday: Int, _ rng: inout Rng) -> [WorkoutSpec] = { _, _ in [] }
}

// weekday: 1 Sunday ... 7 Saturday (Calendar's numbering).
private func walk(_ r: inout Rng, at hour: Double, _ lo: Double, _ hi: Double) -> WorkoutSpec {
  let minutes = r.range(lo, hi).rounded()
  return WorkoutSpec(kind: .walk, startHour: hour + r.range(-0.25, 0.25), minutes: minutes, km: minutes / 60 * r.range(4.6, 5.4))
}

private func run(_ r: inout Rng, km lo: Double, _ hi: Double) -> WorkoutSpec {
  let km = (r.range(lo, hi) * 10).rounded() / 10
  let pace = r.range(5.2, 6.3)  // minutes per km
  return WorkoutSpec(kind: .run, startHour: 7 + r.range(-0.3, 0.3), minutes: (km * pace).rounded(), km: km)
}

private func strength(_ r: inout Rng, at hour: Double) -> WorkoutSpec {
  WorkoutSpec(kind: .strength, startHour: hour, minutes: r.range(45, 65).rounded(), km: 0)
}

private func cycle(_ r: inout Rng, at hour: Double) -> WorkoutSpec {
  let minutes = r.range(40, 90).rounded()
  return WorkoutSpec(kind: .cycle, startHour: hour, minutes: minutes, km: minutes / 60 * r.range(17, 23))
}

private func yoga(_ r: inout Rng, at hour: Double) -> WorkoutSpec {
  WorkoutSpec(kind: .yoga, startHour: hour, minutes: r.pick([45.0, 60, 75]), km: 0)
}

// Any id without a profile below: a moderate office worker.
func defaultPersona(_ id: String, days: Int) -> Persona {
  Persona(
    id: id, days: days, steps: 7000, stepsSD: 1500, sleepHours: 7.1, sleepSD: 0.5, bedtime: 23.0,
    bedtimeSD: 0.5, restingHR: 63, hrv: 44, calendar: .moderate,
    workouts: { wd, r in [3, 7].contains(wd) ? [walk(&r, at: wd == 7 ? 10.5 : 18, 30, 45)] : [] })
}

let personas: [String: Persona] = {
  var all: [Persona] = []
  all.append(Persona(
    id: "maya", days: 60, steps: 7000, stepsSD: 1500, sleepHours: 7.0, sleepSD: 0.4, bedtime: 23.25,
    bedtimeSD: 0.4, restingHR: 62, hrv: 48, calendar: .designer,
    workouts: { wd, r in [2, 4, 7].contains(wd) ? [walk(&r, at: wd == 7 ? 10 : 18, 30, 45)] : [] }))
  all.append(Persona(
    id: "tom", days: 30, steps: 4000, stepsSD: 900, sleepHours: 7.3, sleepSD: 0.5, bedtime: 23.5,
    bedtimeSD: 0.5, restingHR: 71, hrv: 34, calendar: .light))
  all.append(Persona(
    id: "priya", days: 400, steps: 8500, stepsSD: 1800, sleepHours: 7.4, sleepSD: 0.4, bedtime: 22.75,
    bedtimeSD: 0.3, restingHR: 51, hrv: 68, gap: 140...160, calendar: .meetingHeavy,
    workouts: { wd, r in [3, 5, 1].contains(wd) ? [run(&r, km: 5, 10)] : [] }))
  all.append(Persona(
    id: "gareth", days: 200, steps: 9000, stepsSD: 1500, sleepHours: 7.6, sleepSD: 0.5, bedtime: 22.5,
    bedtimeSD: 0.4, restingHR: 63, hrv: 32, calendar: .retiree,
    workouts: { _, r in [walk(&r, at: 10, 40, 60)] }))
  all.append(Persona(
    id: "sam", days: 180, steps: 6500, stepsSD: 1500, sleepHours: 6.0, sleepSD: 0.3, bedtime: 23.75,
    bedtimeSD: 0.4, restingHR: 66, hrv: 40, badDayRate: 0.4, calendar: .meetingHeavy,
    workouts: { wd, r in wd == 7 ? [walk(&r, at: 11, 35, 55)] : [] }))
  all.append(Persona(
    id: "lena", days: 120, steps: 7500, stepsSD: 1600, sleepHours: 7.2, sleepSD: 0.5, bedtime: 23.0,
    bedtimeSD: 0.5, restingHR: 61, hrv: 46, mindfulRate: 0.25, calendar: .moderate,
    workouts: { wd, r in
      switch wd {
      case 2, 5: return [walk(&r, at: 12.5, 25, 40)]
      case 7: return [strength(&r, at: 9.5)]
      default: return []
      }
    }))
  all.append(Persona(
    id: "dan", days: 30, steps: 5000, stepsSD: 1000, sleepHours: 7.0, sleepSD: 0.5, bedtime: 23.5,
    bedtimeSD: 0.5, restingHR: 68, hrv: 38, calendar: .light))
  all.append(Persona(
    id: "alex", days: 60, steps: 8000, stepsSD: 1500, sleepHours: 7.5, sleepSD: 0.4, bedtime: 22.75,
    bedtimeSD: 0.3, restingHR: 55, hrv: 62, bodyMass: (82.4, -0.004, 7), calendar: .gym,
    workouts: { wd, r in
      switch wd {
      case 2, 3, 5, 6: return [strength(&r, at: 18)]
      case 4, 1: return [run(&r, km: 5, 8)]
      default: return []
      }
    }))
  all.append(Persona(
    id: "jo", days: 42, steps: 9000, stepsSD: 1700, sleepHours: 7.0, sleepSD: 0.5, bedtime: 22.75,
    bedtimeSD: 0.4, restingHR: 60, hrv: 50, calendar: .family,
    workouts: { wd, r in (wd == 1 || wd == 7) ? (r.chance(0.35) ? [cycle(&r, at: 9.5)] : []) : (r.chance(0.08) ? [cycle(&r, at: 19)] : []) }))
  all.append(Persona(
    id: "kemi", days: 42, steps: 7000, stepsSD: 1400, sleepHours: 7.2, sleepSD: 0.4, bedtime: 23.0,
    bedtimeSD: 0.4, restingHR: 64, hrv: 44, bodyMass: (76.2, -0.032, 3), calendar: .moderate,
    workouts: { wd, r in [3, 6].contains(wd) ? [walk(&r, at: 18.5, 30, 45)] : [] }))
  all.append(Persona(
    id: "ellie", days: 30, steps: 6500, stepsSD: 2000, sleepHours: 6.9, sleepSD: 1.0, bedtime: 23.75,
    bedtimeSD: 1.4, restingHR: 65, hrv: 42, mindfulRate: 0.7, calendar: .therapy))
  all.append(Persona(
    id: "marcus", days: 60, steps: 7000, stepsSD: 2000, sleepHours: 6.8, sleepSD: 0.5, bedtime: 23.25,
    bedtimeSD: 0.5, restingHR: 60, hrv: 52, badDayRate: 0.22, badNights: false, calendar: .travel,
    workouts: { wd, r in wd == 1 ? [walk(&r, at: 10, 30, 50)] : [] }))
  all.append(Persona(
    id: "chris", days: 300, steps: 7500, stepsSD: 1600, sleepHours: 7.1, sleepSD: 0.5, bedtime: 23.0,
    bedtimeSD: 0.4, restingHR: 62, hrv: 45, calendar: .moderate,
    workouts: { wd, r in [3, 5, 1].contains(wd) ? [walk(&r, at: wd == 1 ? 10.5 : 18, 30, 50)] : [] }))
  all.append(Persona(
    id: "kev", days: 10, steps: 11000, stepsSD: 2500, sleepHours: 7.0, sleepSD: 1.1, bedtime: 0.75 + 24,
    bedtimeSD: 1.3, restingHR: 54, hrv: 70, calendar: .sparse,
    workouts: { wd, r in
      r.chance(0.5) ? [r.chance(0.5) ? run(&r, km: 4, 8) : strength(&r, at: r.pick([12.5, 18.5]))] : []
    }))
  all.append(Persona(
    id: "sue", days: 90, steps: 4200, stepsSD: 1000, sleepHours: 7.0, sleepSD: 0.6, bedtime: 23.25,
    bedtimeSD: 0.6, restingHR: 70, hrv: 33, calendar: .shift))
  all.append(Persona(
    id: "raj", days: 200, steps: 9000, stepsSD: 1800, sleepHours: 7.2, sleepSD: 0.4, bedtime: 23.0,
    bedtimeSD: 0.3, restingHR: 52, hrv: 64, calendar: .meetingHeavy,
    workouts: { wd, r in [2, 4, 7].contains(wd) ? [run(&r, km: 6, 12)] : [] }))
  all.append(Persona(
    id: "bev", days: 60, steps: 3000, stepsSD: 700, sleepHours: 7.4, sleepSD: 0.6, bedtime: 22.75,
    bedtimeSD: 0.5, restingHR: 72, hrv: 28, calendar: .retiree))
  all.append(Persona(
    id: "liam", days: 21, steps: 6500, stepsSD: 2200, sleepHours: 6.8, sleepSD: 0.8, bedtime: 1.5 + 24,
    bedtimeSD: 0.8, restingHR: 64, hrv: 47, calendar: .gig))
  all.append(Persona(
    id: "ines", days: 45, steps: 7500, stepsSD: 1500, sleepHours: 7.2, sleepSD: 0.4, bedtime: 23.0,
    bedtimeSD: 0.4, restingHR: 60, hrv: 50, calendar: .moderate,
    workouts: { wd, r in [3, 7].contains(wd) ? [yoga(&r, at: wd == 7 ? 9.5 : 18.5)] : [] }))
  all.append(Persona(
    id: "pat", days: 120, steps: 5500, stepsSD: 1000, sleepHours: 7.5, sleepSD: 0.5, bedtime: 22.5,
    bedtimeSD: 0.4, restingHR: 66, hrv: 30, calendar: .retiree,
    workouts: { _, r in [walk(&r, at: 10.5, 15, 25)] }))
  all.append(Persona(
    id: "rosa", days: 240, steps: 8500, stepsSD: 1700, sleepHours: 7.0, sleepSD: 0.4, bedtime: 22.75,
    bedtimeSD: 0.3, restingHR: 53, hrv: 60, calendar: .family,
    workouts: { wd, r in [3, 5, 1].contains(wd) ? [run(&r, km: 5, 9)] : [] }))
  all.append(Persona(
    id: "ben", days: 365, steps: 7000, stepsSD: 1500, sleepHours: 7.1, sleepSD: 0.4, bedtime: 23.0,
    bedtimeSD: 0.4, restingHR: 58, hrv: 52, calendar: .moderate,
    workouts: { wd, r in (wd == 1 || wd == 7) && r.chance(0.8) ? [cycle(&r, at: 9)] : [] }))
  all.append(Persona(
    id: "zoe", days: 20, steps: 8000, stepsSD: 2500, sleepHours: 7.3, sleepSD: 1.2, bedtime: 0.5 + 24,
    bedtimeSD: 1.5, restingHR: 62, hrv: 58, calendar: .student))
  all.append(Persona(
    id: "nadia", days: 0, steps: 0, stepsSD: 0, sleepHours: 0, sleepSD: 0, bedtime: 0, bedtimeSD: 0,
    restingHR: 0, hrv: 0, calendar: .none))
  return Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
}()

// One day of a persona's life, shared by the Health and calendar writers so a
// bad night and the late meeting before it fall on the same day.
struct DayPlan {
  let daysAgo: Int
  let midnight: Date
  let weekday: Int
  let bad: Bool  // the night starting this evening is broken / this day's recovery is worse
  let travel: Bool  // marcus: away for work
  let inGap: Bool
  let workouts: [WorkoutSpec]
}

func dayPlans(_ p: Persona, from daysAgoMax: Int, to daysAgoMin: Int, now: Date) -> [DayPlan] {
  let cal = Calendar.current
  let today = cal.startOfDay(for: now)
  var travelDays = Set<Int>()
  if p.calendar == .travel {
    // A 2-3 day trip roughly every 16 days, laid over a fixed span so the
    // Health and calendar writers, which ask for different spans, agree.
    var d = 500
    var r = Rng("\(p.id)/trips")
    while d >= -30 {
      let len = r.int(2, 3)
      for k in 0..<len { travelDays.insert(d - k) }
      d -= len + r.int(11, 19)
    }
  }
  return stride(from: daysAgoMax, through: daysAgoMin, by: -1).map { ago in
    let midnight = cal.date(byAdding: .day, value: -ago, to: today)!
    let weekday = cal.component(.weekday, from: midnight)
    var r = Rng("\(p.id)/day/\(ago)")
    let travel = travelDays.contains(ago)
    let bad = r.chance(p.badDayRate) || travel
    let inGap = p.gap?.contains(ago) ?? false
    let workouts = (inGap || travel) ? [] : p.workouts(weekday, &r)
    return DayPlan(daysAgo: ago, midnight: midnight, weekday: weekday, bad: bad, travel: travel, inGap: inGap, workouts: workouts)
  }
}
